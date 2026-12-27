use std::cmp::Ordering;
use std::ffi::{CStr, OsStr};
use std::os::unix::ffi::OsStrExt;
use std::path::{Path, PathBuf};

use objc2::rc::Retained;
use objc2_app_kit::{
    NSApplicationActivationOptions, NSApplicationActivationPolicy, NSRunningApplication,
};
use objc2_foundation::{NSBundle, NSURL};

const STAGE_ID: &str = "de.agentauthority.tauri-stage";
const PRODUCT_ID: &str = "de.agentauthority.observer";

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum PackageKind {
    Stage,
    AppKitProduct,
    TauriProduct,
}

#[derive(Debug, PartialEq, Eq)]
struct Package {
    kind: PackageKind,
    bundle: PathBuf,
    executable: PathBuf,
}

impl Package {
    fn new(identifier: String, bundle: PathBuf, executable: PathBuf) -> Option<Self> {
        let kind = match (identifier.as_str(), executable.file_name()?.to_str()?) {
            (STAGE_ID, "agent-authority-desktop") => PackageKind::Stage,
            (PRODUCT_ID, "AgentAuthorityMac") => PackageKind::AppKitProduct,
            (PRODUCT_ID, "agent-authority-desktop") => PackageKind::TauriProduct,
            _ => return None,
        };
        if bundle.extension() != Some(OsStr::new("app"))
            || executable != bundle.join("Contents/MacOS").join(executable.file_name()?)
        {
            return None;
        }
        Some(Self {
            kind,
            bundle,
            executable,
        })
    }

    fn is_family_install(&self, home: &Path) -> bool {
        self.kind != PackageKind::Stage
            && (self.bundle == Path::new("/Applications/Agent Authority.app")
                || self.bundle == home.join("Applications/Agent Authority.app"))
    }
}

#[derive(Clone, Copy)]
struct Launch {
    pid: i32,
    started_at: Option<f64>,
}

impl Launch {
    fn compare(self, other: Self) -> Ordering {
        let time = |started: Option<f64>| {
            started
                .filter(|value| value.is_finite())
                .unwrap_or(f64::INFINITY)
        };
        time(self.started_at)
            .total_cmp(&time(other.started_at))
            .then_with(|| self.pid.cmp(&other.pid))
    }
}

pub(crate) fn activate_existing_owner() -> bool {
    let Some(owner) = older_owner() else {
        return false;
    };
    activate_owner(&owner);
    !owner.isTerminated()
}

fn activate_owner(owner: &NSRunningApplication) -> bool {
    if owner.isTerminated() {
        return false;
    }
    owner.unhide();
    // Keep the AppKit activation behavior on the minimum supported macOS 12.
    #[allow(deprecated)]
    let requested = owner.activateWithOptions(
        NSApplicationActivationOptions::ActivateAllWindows
            | NSApplicationActivationOptions::ActivateIgnoringOtherApps,
    );
    requested && !owner.isTerminated()
}

pub(crate) fn family_home() -> Option<PathBuf> {
    let bundle = NSBundle::mainBundle();
    if bundle.bundleIdentifier()?.to_string() != PRODUCT_ID {
        return None;
    }
    let home = account_home()?;
    family_package(&bundle, &home)?;
    Some(home)
}

pub(crate) fn is_live_family_caller(home: &Path) -> bool {
    let bundle = NSBundle::mainBundle();
    let Some(package) = family_package(&bundle, home) else {
        return false;
    };
    let running = NSRunningApplication::currentApplication();
    launch(&running).is_some_and(|app| u32::try_from(app.pid).ok() == Some(std::process::id()))
        && running.activationPolicy() == NSApplicationActivationPolicy::Regular
        && running.isActive()
        && running
            .bundleIdentifier()
            .is_some_and(|id| id.to_string() == PRODUCT_ID)
        && running.bundleURL().as_deref().and_then(file_path) == Some(package.bundle)
        && running.executableURL().as_deref().and_then(file_path) == Some(package.executable)
}

fn family_package(bundle: &NSBundle, home: &Path) -> Option<Package> {
    let package = Package::new(
        bundle.bundleIdentifier()?.to_string(),
        file_path(&bundle.bundleURL())?,
        bundle.executableURL().as_deref().and_then(file_path)?,
    )?;
    // Both conventional installations match the broker registry search. The
    // broker still checks its live registration, policy, PID and native caller.
    if package.kind != PackageKind::TauriProduct
        || !package.is_family_install(home)
        || package.bundle.canonicalize().ok()? != package.bundle
        || package.executable.canonicalize().ok()? != package.executable
        || std::env::current_exe().ok()? != package.executable
    {
        return None;
    }
    Some(package)
}

#[cfg(feature = "local-product-testhost")]
pub(crate) fn admit_product_start() -> Result<bool, &'static str> {
    let own_bundle = NSBundle::mainBundle();
    let home = account_home().ok_or("Cannot resolve the Agent Authority product account.")?;
    let package = family_package(&own_bundle, &home)
        .ok_or("Agent Authority Tauri requires its canonical product bundle and executable.")?;
    let current = NSRunningApplication::currentApplication();
    let own_launch = launch(&current)
        .filter(|value| u32::try_from(value.pid).ok() == Some(std::process::id()))
        .ok_or("Cannot identify the Agent Authority Tauri launch owner.")?;
    if running_package(&current).as_ref() != Some(&package) {
        return Err(
            "The running Agent Authority identity does not match its installed product bundle.",
        );
    }

    let identifier = own_bundle
        .bundleIdentifier()
        .ok_or("Missing Agent Authority product identity.")?;
    let running = NSRunningApplication::runningApplicationsWithBundleIdentifier(&identifier);
    let mut existing = None;
    for app in running.iter() {
        let Some(candidate_launch) = launch(&app) else {
            continue;
        };
        if candidate_launch.pid == own_launch.pid {
            continue;
        }
        match compare_product_owner(
            &package,
            &home,
            own_launch,
            running_package(&app).as_ref(),
            candidate_launch,
        ) {
            ProductOwner::Conflict => {
                return Err("Another Agent Authority product process is running. Quit it before opening this installation.");
            }
            ProductOwner::EarlierOwner
                if existing.as_ref().is_none_or(|(earlier, _): &(Launch, _)| {
                    candidate_launch.compare(*earlier) == Ordering::Less
                }) =>
            {
                existing = Some((candidate_launch, app));
            }
            ProductOwner::EarlierOwner | ProductOwner::LaterOwner => {}
        }
    }
    if let Some((_, owner)) = existing {
        if activate_owner(&owner) {
            return Ok(true);
        }
        return Err("The earlier Agent Authority owner could not be activated.");
    }
    Ok(false)
}

#[cfg(feature = "local-product-testhost")]
fn running_package(app: &NSRunningApplication) -> Option<Package> {
    // The old AppKit binary may have moved with a replacement bundle while its
    // process remains alive. Do not require its executable to exist on disk
    // when recognizing a conflict through the native running-app record.
    Package::new(
        app.bundleIdentifier()?.to_string(),
        app.bundleURL().as_deref().and_then(file_path)?,
        app.executableURL().as_deref().and_then(file_path)?,
    )
}

#[cfg(any(feature = "local-product-testhost", test))]
#[derive(Debug, PartialEq, Eq)]
enum ProductOwner {
    Conflict,
    EarlierOwner,
    LaterOwner,
}

#[cfg(any(feature = "local-product-testhost", test))]
fn compare_product_owner(
    current: &Package,
    home: &Path,
    current_launch: Launch,
    observed: Option<&Package>,
    observed_launch: Launch,
) -> ProductOwner {
    let Some(other) = observed else {
        return ProductOwner::Conflict;
    };
    if !other.is_family_install(home) || other != current {
        return ProductOwner::Conflict;
    }
    if observed_launch.compare(current_launch) == Ordering::Less {
        ProductOwner::EarlierOwner
    } else {
        ProductOwner::LaterOwner
    }
}

fn account_home() -> Option<PathBuf> {
    let mut entry = std::mem::MaybeUninit::<libc::passwd>::uninit();
    let mut result = std::ptr::null_mut();
    let mut buffer = [0; 16 * 1024];
    // getpwuid_r fills the supplied buffers for the real UID of this native process.
    let status = unsafe {
        libc::getpwuid_r(
            libc::getuid(),
            entry.as_mut_ptr(),
            buffer.as_mut_ptr(),
            buffer.len(),
            &mut result,
        )
    };
    if status != 0 || result.is_null() {
        return None;
    }
    // Copy the path before releasing the account lookup buffer.
    let directory = unsafe { entry.assume_init() }.pw_dir;
    if directory.is_null() {
        return None;
    }
    let bytes = unsafe { CStr::from_ptr(directory) }.to_bytes();
    let path = PathBuf::from(OsStr::from_bytes(bytes));
    path.is_absolute().then_some(path)
}

fn older_owner() -> Option<Retained<NSRunningApplication>> {
    let bundle = NSBundle::mainBundle();
    let identifier = bundle.bundleIdentifier()?;
    let package = Package::new(
        identifier.to_string(),
        canonical_path(&bundle.bundleURL())?,
        bundle.executableURL().as_deref().and_then(canonical_path)?,
    )?;
    if std::env::current_exe().ok()?.canonicalize().ok()? != package.executable {
        return None;
    }
    let current = NSRunningApplication::currentApplication();
    let current_launch = launch(&current)?;
    if u32::try_from(current_launch.pid).ok()? != std::process::id() {
        return None;
    }

    NSRunningApplication::runningApplicationsWithBundleIdentifier(&identifier)
        .iter()
        .filter_map(|app| {
            let candidate_launch = launch(&app)?;
            if candidate_launch.pid == current_launch.pid
                || candidate_launch.compare(current_launch) != Ordering::Less
            {
                return None;
            }
            let candidate = Package::new(
                app.bundleIdentifier()?.to_string(),
                app.bundleURL().as_deref().and_then(canonical_path)?,
                app.executableURL().as_deref().and_then(canonical_path)?,
            )?;
            (candidate == package).then_some((candidate_launch, app))
        })
        .min_by(|(left, _), (right, _)| left.compare(*right))
        .map(|(_, owner)| owner)
}

fn launch(application: &NSRunningApplication) -> Option<Launch> {
    let pid = application.processIdentifier();
    if pid <= 1 || application.isTerminated() {
        return None;
    }
    Some(Launch {
        pid,
        started_at: application
            .launchDate()
            .map(|date| date.timeIntervalSince1970()),
    })
}

fn canonical_path(url: &NSURL) -> Option<PathBuf> {
    file_path(url)?.canonicalize().ok()
}

fn file_path(url: &NSURL) -> Option<PathBuf> {
    if !url.isFileURL() {
        return None;
    }
    // Copy the native filesystem representation while this file URL is retained.
    let bytes = unsafe { CStr::from_ptr(url.fileSystemRepresentation().as_ptr()) }.to_bytes();
    Some(PathBuf::from(OsStr::from_bytes(bytes)))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn package(id: &str, bundle: &str, executable: &str) -> Option<Package> {
        let bundle = PathBuf::from(bundle);
        Package::new(
            id.into(),
            bundle.clone(),
            bundle.join("Contents/MacOS").join(executable),
        )
    }

    #[test]
    fn copies_and_namespaces_do_not_share_a_launch_owner() {
        let main = "/Applications/Agent Authority Tauri.app";
        let review = "/private/tmp/Review/Agent Authority Tauri.app";
        let executable = "agent-authority-desktop";
        assert_eq!(
            package(STAGE_ID, main, executable),
            package(STAGE_ID, main, executable)
        );
        assert_ne!(
            package(STAGE_ID, main, executable),
            package(STAGE_ID, review, executable)
        );
        assert_ne!(
            package(PRODUCT_ID, main, executable),
            package(STAGE_ID, main, executable)
        );
        assert!(package(STAGE_ID, main, "AgentAuthorityMac").is_none());
        assert!(package("de.agentauthority.test-fixture", main, executable).is_none());
        assert!(package(STAGE_ID, "/private/tmp/unpackaged", executable).is_none());
        assert!(package(
            PRODUCT_ID,
            "/Applications/Agent Authority.app",
            "AgentAuthorityMac"
        )
        .is_some());
    }

    #[test]
    fn oldest_known_launch_wins_and_pid_breaks_equal_or_missing_dates() {
        let launch = |pid, started_at| Launch { pid, started_at };
        assert_eq!(
            launch(50, Some(1.0)).compare(launch(20, Some(2.0))),
            Ordering::Less
        );
        assert_eq!(
            launch(20, Some(1.0)).compare(launch(50, Some(1.0))),
            Ordering::Less
        );
        assert_eq!(
            launch(50, Some(1.0)).compare(launch(20, None)),
            Ordering::Less
        );
        assert_eq!(
            launch(20, None).compare(launch(50, Some(f64::NAN))),
            Ordering::Less
        );
    }

    #[test]
    fn only_the_same_tauri_product_executable_can_own_a_product_launch() {
        let home = Path::new("/Users/current");
        let install = "/Users/current/Applications/Agent Authority.app";
        let other_install = "/Applications/Agent Authority.app";
        let review = "/private/tmp/Agent Authority.app";
        let current = package(PRODUCT_ID, install, "agent-authority-desktop").unwrap();
        let launch = |pid| Launch {
            pid,
            started_at: Some(f64::from(pid)),
        };
        let classify = |other: Option<Package>, pid| {
            compare_product_owner(&current, home, launch(22), other.as_ref(), launch(pid))
        };
        assert_eq!(
            classify(package(PRODUCT_ID, install, "agent-authority-desktop"), 21),
            ProductOwner::EarlierOwner
        );
        assert_eq!(
            classify(package(PRODUCT_ID, install, "agent-authority-desktop"), 23),
            ProductOwner::LaterOwner
        );
        for path in [install, other_install, review] {
            assert_eq!(
                classify(package(PRODUCT_ID, path, "AgentAuthorityMac"), 21),
                ProductOwner::Conflict
            );
        }
        assert_eq!(
            classify(
                package(PRODUCT_ID, other_install, "agent-authority-desktop"),
                21
            ),
            ProductOwner::Conflict
        );
        assert_eq!(
            classify(package(PRODUCT_ID, install, "unexpected"), 21),
            ProductOwner::Conflict
        );
        assert_eq!(classify(None, 21), ProductOwner::Conflict);
    }

    #[test]
    fn family_requires_a_conventional_product_installation_for_this_account() {
        let home = Path::new("/Users/current");
        for bundle in [
            "/Applications/Agent Authority.app",
            "/Users/current/Applications/Agent Authority.app",
        ] {
            assert!(package(PRODUCT_ID, bundle, "AgentAuthorityMac")
                .unwrap()
                .is_family_install(home));
            assert!(package(PRODUCT_ID, bundle, "agent-authority-desktop")
                .unwrap()
                .is_family_install(home));
            assert!(!package(STAGE_ID, bundle, "agent-authority-desktop")
                .unwrap()
                .is_family_install(home));
        }
        for bundle in [
            "/Users/another/Applications/Agent Authority.app",
            "/private/tmp/Agent Authority.app",
            "/Applications/Agent Authority Review.app",
        ] {
            assert!(!package(PRODUCT_ID, bundle, "AgentAuthorityMac")
                .unwrap()
                .is_family_install(home));
        }
    }
}
