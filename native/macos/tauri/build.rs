use std::{env, path::PathBuf, process::Command};

#[allow(dead_code)]
mod package_policy;

use package_policy::HostRole;

fn main() {
    let role = enforce_package_identity();
    tauri_build::try_build(tauri_build::Attributes::new().app_manifest(
        tauri_build::AppManifest::new().commands(&[
            "project_local_report",
            "pick_local_source",
            "refresh_local_source",
            "cancel_local_source",
            "read_legacy_showbox",
        ]),
    ))
    .expect("build Agent Authority desktop resources");
    build_native_swift_modules(role);
}

fn enforce_package_identity() -> HostRole {
    use tauri_utils::{
        config::{parse, Config},
        platform::Target,
    };
    println!("cargo:rerun-if-changed=release-contract.json");
    println!("cargo:rerun-if-env-changed=TAURI_CONFIG");
    let target = Target::from_triple(&env::var("TARGET").expect("Cargo target"));
    let root = env::current_dir().expect("Tauri configuration root");
    let (mut value, _) = parse::read_from(target, &root).expect("read Tauri package configuration");
    if let Some(overlay) = env::var_os("TAURI_CONFIG") {
        let overlay = overlay.to_str().expect("UTF-8 Tauri configuration overlay");
        json_patch::merge(
            &mut value,
            &serde_json::from_str(overlay).expect("valid Tauri configuration overlay"),
        );
    }
    let config: Config =
        serde_json::from_value(value).expect("valid effective Tauri configuration");
    HostRole::for_configuration(
        env::var_os("CARGO_FEATURE_LOCAL_PRODUCT_TESTHOST").is_some(),
        &config.identifier,
        config.product_name.as_deref(),
        config.main_binary_name.as_deref(),
        config.bundle.active,
    )
    .expect("Agent Authority Tauri release policy")
}

fn build_native_swift_modules(role: HostRole) {
    let cargo_triple = env::var("TARGET").expect("Cargo target");
    let target = match cargo_triple.as_str() {
        "x86_64-apple-darwin" => "x86_64-apple-macosx12.0",
        "aarch64-apple-darwin" => "arm64-apple-macosx12.0",
        _ => panic!("the Agent Authority desktop host requires macOS"),
    };
    println!("cargo:rerun-if-env-changed=DEVELOPER_DIR");
    let lookup = Command::new("xcrun")
        .args(["--find", "swiftc"])
        .output()
        .expect("locate the selected Xcode's Swift compiler");
    assert!(
        lookup.status.success(),
        "swiftc must be available through xcrun"
    );
    let compiler = PathBuf::from(
        String::from_utf8(lookup.stdout)
            .expect("UTF-8 Swift path")
            .trim(),
    );
    let toolchain = compiler.ancestors().nth(2).expect("Swift toolchain/usr");
    let output = PathBuf::from(env::var_os("OUT_DIR").expect("Cargo OUT_DIR"));
    compile_swift_library(
        target,
        &output,
        "AuthorityShowboxLegacy",
        "authority_showbox_legacy",
        &["AuthorityShowboxLegacy.swift"],
    );
    match role {
        HostRole::Stage => {
            compile_swift_library(
                target,
                &output,
                "AuthorityStageAccess",
                "authority_stage_access",
                &[
                    "AuthorityStageAccess.swift",
                    "../Sources/AuthorityNativeTestHost/NativeAccessStatus.swift",
                ],
            );
            println!("cargo:rustc-link-lib=static=authority_stage_access");
        }
        HostRole::LocalProductTestHost => {
            link_product_test_host(&output, target);
            compile_swift_library(
                target,
                &output,
                "AuthorityWindowMagnet",
                "authority_window_magnet",
                &[
                    "../Sources/AgentAuthorityMac/FamilyWindowMagnet.swift",
                    "AuthorityWindowMagnet.swift",
                ],
            );
            println!("cargo:rustc-link-lib=static=authority_window_magnet");
        }
    }
    println!("cargo:rustc-link-search=native={}", output.display());
    println!(
        "cargo:rustc-link-search=native={}",
        toolchain.join("lib/swift/macosx").display()
    );
    println!("cargo:rustc-link-search=native=/usr/lib/swift");
    println!("cargo:rustc-link-lib=static=authority_showbox_legacy");
    println!("cargo:rustc-link-lib=framework=ApplicationServices");
    println!("cargo:rustc-link-lib=framework=CoreGraphics");
    println!("cargo:rustc-link-arg=-Wl,-rpath,/usr/lib/swift");
}

fn link_product_test_host(output: &std::path::Path, triple: &str) {
    println!("cargo:rerun-if-changed=../Package.swift");
    println!("cargo:rerun-if-changed=../Sources");
    let scratch = output.join("swift-product-testhost");
    let package = env::current_dir()
        .expect("Tauri configuration root")
        .parent()
        .expect("native macOS package root")
        .to_path_buf();
    let swift = || {
        let mut command = Command::new("xcrun");
        command
            .args(["swift", "build", "--package-path"])
            .arg(&package)
            .arg("--scratch-path")
            .arg(&scratch)
            .args(["--triple", triple, "--configuration", "release"])
            .env("MACOSX_DEPLOYMENT_TARGET", "12.0");
        command
    };
    let status = swift()
        .args(["--jobs", "1", "--product", "AuthorityTauriProductTestHost"])
        .status()
        .expect("compile static native product TestHost");
    assert!(
        status.success(),
        "native product TestHost archive did not build"
    );

    let bin_path = swift()
        .arg("--show-bin-path")
        .output()
        .expect("locate native product TestHost archive");
    assert!(
        bin_path.status.success(),
        "native product TestHost path unavailable"
    );
    let directory = PathBuf::from(
        String::from_utf8(bin_path.stdout)
            .expect("UTF-8 Swift archive directory")
            .trim(),
    );
    assert!(
        directory
            .join("libAuthorityTauriProductTestHost.a")
            .is_file(),
        "native product TestHost archive missing"
    );
    println!("cargo:rustc-link-search=native={}", directory.display());
    println!("cargo:rustc-link-lib=static=AuthorityTauriProductTestHost");
    for framework in [
        "AppKit",
        "Carbon",
        "Foundation",
        "Security",
        "SystemExtensions",
        "UniformTypeIdentifiers",
    ] {
        println!("cargo:rustc-link-lib=framework={framework}");
    }
}

fn compile_swift_library(
    target: &str,
    output: &std::path::Path,
    module: &str,
    library: &str,
    sources: &[&str],
) {
    for source in sources {
        println!("cargo:rerun-if-changed={source}");
    }
    let status = Command::new("xcrun")
        .args(["--sdk", "macosx", "swiftc", "-target", target])
        .args([
            "-parse-as-library",
            "-emit-library",
            "-static",
            "-module-name",
            module,
        ])
        .args(sources)
        .arg("-o")
        .arg(output.join(format!("lib{library}.a")))
        .status()
        .expect("run Swift compiler");
    assert!(
        status.success(),
        "Agent Authority Swift module {module} did not compile"
    );
}
