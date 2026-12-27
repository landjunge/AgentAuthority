use std::io::Read;
use std::path::Path;
use std::process::{Command, Stdio};
use std::sync::{mpsc, Mutex, PoisonError};
use std::time::{Duration, Instant};

use serde_json::Value;

const MAX_REPLY_BYTES: u64 = 65_536;
const BROKER_TIMEOUT: Duration = Duration::from_millis(30_500);

#[derive(Clone, Copy)]
pub(crate) struct Product {
    pub(crate) id: &'static str,
    pub(crate) title: &'static str,
}

pub(crate) const PRODUCTS: [Product; 6] = [
    Product {
        id: "kirabridge",
        title: "KiraBridge",
    },
    Product {
        id: "threaddesk",
        title: "ThreadDesk",
    },
    Product {
        id: "4allpass",
        title: "4AllPass",
    },
    Product {
        id: "tollgate",
        title: "TollGate",
    },
    Product {
        id: "agent-authority",
        title: "Agent Authority",
    },
    Product {
        id: "kiros",
        title: "KirOS",
    },
];

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Outcome {
    Focused,
    Rejected,
    Unavailable,
    Busy,
    Uncertain,
}

#[derive(Default)]
enum Phase {
    #[default]
    Ready,
    Running,
    Uncertain,
}

#[derive(Default)]
pub(crate) struct Gate(Mutex<Phase>);

impl Gate {
    pub(crate) fn begin(&self) -> Result<(), Outcome> {
        let mut phase = self.0.lock().unwrap_or_else(PoisonError::into_inner);
        match *phase {
            Phase::Ready => {
                *phase = Phase::Running;
                Ok(())
            }
            Phase::Running => Err(Outcome::Busy),
            Phase::Uncertain => Err(Outcome::Uncertain),
        }
    }

    pub(crate) fn finish(&self, outcome: Outcome) {
        *self.0.lock().unwrap_or_else(PoisonError::into_inner) = if outcome == Outcome::Uncertain {
            Phase::Uncertain
        } else {
            Phase::Ready
        };
    }
}

fn arguments(target: &str, pid: u32) -> Option<[String; 7]> {
    if pid <= 1 || pid > i32::MAX as u32 || !PRODUCTS.iter().any(|product| product.id == target) {
        return None;
    }
    Some([
        "--principal".into(),
        "local".into(),
        "family".into(),
        "switch".into(),
        target.into(),
        "--source-pid".into(),
        pid.to_string(),
    ])
}

fn receipt(status: Option<i32>, bytes: &[u8], target: &str) -> Outcome {
    if bytes.len() as u64 > MAX_REPLY_BYTES {
        return Outcome::Uncertain;
    }
    let Ok(reply) = serde_json::from_slice::<Value>(bytes) else {
        return Outcome::Uncertain;
    };
    let unknown = reply.get("execution_outcome_unknown");
    if unknown.is_some_and(|value| value.as_bool() != Some(false)) {
        return Outcome::Uncertain;
    }
    match (status, reply.get("success").and_then(Value::as_bool)) {
        (Some(0), Some(true)) => {
            let bounds = |key| reply.get("actual_outer_bounds")?.get(key)?.as_f64();
            let geometry = ["x", "y", "width", "height"].iter().all(|&key| {
                bounds(key).is_some_and(|number| {
                    number.is_finite() && (!matches!(key, "width" | "height") || number > 0.0)
                })
            });
            if reply.get("error").is_none()
                && reply.get("active_product").and_then(Value::as_str) == Some(target)
                && reply.get("visible_family_windows").and_then(Value::as_u64) == Some(1)
                && geometry
            {
                return Outcome::Focused;
            }
        }
        (Some(2), Some(false)) => {
            let error_field = |key| reply.get("error")?.get(key)?.as_str();
            if unknown.is_some()
                && error_field("code").is_some_and(|value| !value.is_empty())
                && error_field("message").is_some_and(|value| !value.is_empty())
            {
                return Outcome::Rejected;
            }
        }
        _ => {}
    }
    Outcome::Uncertain
}

pub(crate) fn run(home: &Path, product: Product) -> Outcome {
    run_before(home, product, BROKER_TIMEOUT)
}

fn run_before(home: &Path, product: Product, timeout: Duration) -> Outcome {
    let Some(argv) = arguments(product.id, std::process::id()) else {
        return Outcome::Unavailable;
    };
    let deadline = Instant::now() + timeout;
    let home = home.to_owned();
    let (send, receive) = mpsc::sync_channel(1);
    // Keep the original CLI owned and let it finish after a UI timeout. Killing
    // or starting another invocation would not reconcile a possibly admitted switch.
    let worker = std::thread::Builder::new()
        .name("family-broker".into())
        .spawn(move || {
            let result = if Instant::now() >= deadline {
                Outcome::Unavailable
            } else {
                invoke(&home, argv, product)
            };
            let _ = send.send(result);
        });
    if worker.is_err() {
        return Outcome::Unavailable;
    }
    receive
        .recv_timeout(deadline.saturating_duration_since(Instant::now()))
        .unwrap_or(Outcome::Uncertain)
}

fn invoke(home: &Path, argv: [String; 7], product: Product) -> Outcome {
    let mut command = Command::new(home.join(".local/bin/kirabridge"));
    let Ok(mut child) = command
        .args(argv)
        .env_clear()
        .env("HOME", home)
        .env("PATH", "/usr/bin:/bin:/usr/sbin:/sbin")
        .env("LANG", "en_US.UTF-8")
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
    else {
        return Outcome::Unavailable;
    };
    let stdout = child.stdout.take();
    std::thread::scope(|scope| {
        let reader = scope.spawn(move || {
            let mut bytes = Vec::new();
            stdout?
                .take(MAX_REPLY_BYTES + 1)
                .read_to_end(&mut bytes)
                .ok()?;
            Some(bytes)
        });
        // Reap the exact CLI even if an inherited pipe outlives that process.
        let status = child.wait();
        match (status, reader.join()) {
            (Ok(status), Ok(Some(bytes))) => receipt(status.code(), &bytes, product.id),
            _ => Outcome::Uncertain,
        }
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::os::unix::fs::PermissionsExt;
    use std::path::PathBuf;
    use std::time::{SystemTime, UNIX_EPOCH};

    struct Fixture(PathBuf);

    impl Fixture {
        fn new(script: &str) -> Self {
            let nonce = SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos();
            let home = std::env::temp_dir()
                .join(format!("authority-broker-{}-{nonce}", std::process::id()));
            fs::create_dir(&home).unwrap();
            fs::create_dir_all(home.join(".local/bin")).unwrap();
            let executable = home.join(".local/bin/kirabridge");
            fs::write(&executable, format!("#!/bin/sh\n{script}\n")).unwrap();
            fs::set_permissions(executable, fs::Permissions::from_mode(0o700)).unwrap();
            Self(home)
        }
    }

    impl Drop for Fixture {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    fn focused() -> Value {
        serde_json::json!({"success":true,"active_product":"threaddesk","visible_family_windows":1,
            "actual_outer_bounds":{"x":-200,"y":20,"width":1358,"height":664}})
    }

    #[test]
    fn kiros_requires_its_own_receipt() {
        assert_eq!(PRODUCTS.iter().filter(|p| p.id == "kiros").count(), 1);
        assert!(arguments("kiros", 42).is_some());
        assert!(arguments("KiROS", 42).is_none());
        let mut reply = focused();
        let check = |value: &Value| receipt(Some(0), &serde_json::to_vec(value).unwrap(), "kiros");
        assert_eq!(check(&reply), Outcome::Uncertain);
        reply["active_product"] = Value::String("kiros".into());
        assert_eq!(check(&reply), Outcome::Focused);
    }

    #[test]
    fn fixed_catalog_uses_only_the_native_process_identity() {
        for product in PRODUCTS {
            assert_eq!(
                arguments(product.id, 42).unwrap(),
                [
                    "--principal",
                    "local",
                    "family",
                    "switch",
                    product.id,
                    "--source-pid",
                    "42"
                ]
            );
        }
        for (target, pid) in [
            ("../agent-authority", 42),
            ("target --source-pid", 42),
            ("4allpass", 1),
            ("tollgate", u32::MAX),
        ] {
            assert!(arguments(target, pid).is_none());
        }
    }

    #[test]
    fn positive_receipt_requires_the_exact_effect() {
        let check = |status, value: &Value, target| {
            receipt(status, &serde_json::to_vec(value).unwrap(), target)
        };
        assert_eq!(check(Some(0), &focused(), "threaddesk"), Outcome::Focused);
        assert_eq!(check(None, &focused(), "threaddesk"), Outcome::Uncertain);
        assert_eq!(check(Some(0), &focused(), "4allpass"), Outcome::Uncertain);
        for (key, replacement) in [
            ("execution_outcome_unknown", Value::Bool(true)),
            ("execution_outcome_unknown", Value::Null),
            ("visible_family_windows", serde_json::json!(1.0)),
            ("visible_family_windows", serde_json::json!(2)),
            (
                "actual_outer_bounds",
                serde_json::json!({"x":0,"y":0,"width":0,"height":10}),
            ),
            (
                "actual_outer_bounds",
                serde_json::json!({"x":false,"y":0,"width":10,"height":10}),
            ),
            ("error", Value::Null),
        ] {
            let mut answer = focused();
            answer[key] = replacement;
            assert_eq!(check(Some(0), &answer, "threaddesk"), Outcome::Uncertain);
        }
        assert_eq!(
            receipt(
                Some(0),
                &vec![b' '; (MAX_REPLY_BYTES + 1) as usize],
                "threaddesk"
            ),
            Outcome::Uncertain
        );
    }

    #[test]
    fn explicit_rejection_releases_the_gate_but_uncertainty_does_not() {
        let gate = Gate::default();
        let rejected = br#"{"success":false,"execution_outcome_unknown":false,"error":{"code":"denied","message":"Denied"}}"#;
        let unknown = br#"{"success":false,"error":{"code":"denied","message":"Denied"}}"#;
        assert!(gate.begin().is_ok());
        assert_eq!(gate.begin(), Err(Outcome::Busy));
        assert_eq!(receipt(Some(2), rejected, "threaddesk"), Outcome::Rejected);
        gate.finish(Outcome::Rejected);
        assert!(gate.begin().is_ok());
        assert_eq!(receipt(Some(1), rejected, "threaddesk"), Outcome::Uncertain);
        assert_eq!(receipt(Some(2), unknown, "threaddesk"), Outcome::Uncertain);
        gate.finish(Outcome::Uncertain);
        assert_eq!(gate.begin(), Err(Outcome::Uncertain));
    }

    #[test]
    fn invokes_the_fixed_local_broker_with_the_callers_pid() {
        let fixture = Fixture::new(&format!(
            "printf '%s\\n' \"$@\" > \"$HOME/argv\"\nprintf '%s\\n' '{}'",
            focused()
        ));
        assert_eq!(run(&fixture.0, PRODUCTS[1]), Outcome::Focused);
        let observed = fs::read_to_string(fixture.0.join("argv")).unwrap();
        assert_eq!(
            observed.lines().collect::<Vec<_>>(),
            arguments("threaddesk", std::process::id()).unwrap()
        );
    }

    #[test]
    fn timeout_keeps_the_original_attempt_alive_and_prevents_replay() {
        let fixture = Fixture::new(&format!(
            "printf x > \"$HOME/started\"\nn=0\nwhile [ ! -f \"$HOME/release\" ] && [ \"$n\" -lt 100 ]; do /bin/sleep 0.02; n=$((n + 1)); done\n[ -f \"$HOME/release\" ] || exit 3\nprintf x > \"$HOME/completed\"\nprintf '%s\\n' '{}'",
            focused()
        ));
        let gate = Gate::default();
        assert!(gate.begin().is_ok());
        let result = run_before(&fixture.0, PRODUCTS[1], Duration::from_millis(500));
        assert_eq!(result, Outcome::Uncertain);
        assert!(fixture.0.join("started").is_file());
        gate.finish(result);
        assert_eq!(gate.begin(), Err(Outcome::Uncertain));
        fs::write(fixture.0.join("release"), b"release").unwrap();
        let deadline = Instant::now() + Duration::from_secs(2);
        while !fixture.0.join("completed").is_file() && Instant::now() < deadline {
            std::thread::sleep(Duration::from_millis(10));
        }
        assert!(fixture.0.join("completed").is_file());
        assert_eq!(gate.begin(), Err(Outcome::Uncertain));
    }
}
