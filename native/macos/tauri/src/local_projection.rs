use std::io::{self, Read, Write};
use std::path::Path;
use std::process::{Command, ExitStatus, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::thread;
use std::time::{Duration, Instant};

use crate::child_processes::{ChildProcesses, OwnedChild};

pub const MAX_REPORT_BYTES: usize = 8 * 1024 * 1024;
const MAX_PROJECTION_BYTES: u64 = 32 * 1024 * 1024;
const PROJECTION_TIMEOUT: Duration = Duration::from_secs(30);

pub fn project_report(
    processes: &ChildProcesses,
    helper: &Path,
    report: &[u8],
) -> io::Result<Vec<u8>> {
    project_report_before(
        processes,
        helper,
        report,
        Instant::now() + PROJECTION_TIMEOUT,
        None,
    )
}

pub fn project_report_before(
    processes: &ChildProcesses,
    helper: &Path,
    report: &[u8],
    deadline: Instant,
    cancelled: Option<&AtomicBool>,
) -> io::Result<Vec<u8>> {
    if report.is_empty() || report.len() > MAX_REPORT_BYTES {
        return Err(invalid_report());
    }
    check_operation(deadline, cancelled)?;

    let mut child = processes.spawn(
        Command::new(helper)
            .env_clear()
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::null()),
    )?;
    let mut input = child
        .stdin
        .take()
        .expect("projection child has a stdin pipe");
    let output = child
        .stdout
        .take()
        .expect("projection child has a stdout pipe");

    thread::scope(|scope| {
        let writer = scope.spawn(move || input.write_all(report));
        let reader = scope.spawn(move || {
            let mut response = Vec::new();
            output
                .take(MAX_PROJECTION_BYTES + 1)
                .read_to_end(&mut response)?;
            Ok::<_, io::Error>(response)
        });
        let status = wait_for_exit(&mut child, deadline, cancelled);
        let write_result = writer.join().map_err(|_| pipe_error())?;
        let response = reader.join().map_err(|_| pipe_error())??;

        if !status?.success() {
            return Err(invalid_report());
        }
        write_result?;
        if response.is_empty() || response.len() as u64 > MAX_PROJECTION_BYTES {
            return Err(io::Error::new(
                io::ErrorKind::InvalidData,
                "Invalid report projection",
            ));
        }
        Ok(response)
    })
}

fn wait_for_exit(
    child: &mut OwnedChild,
    deadline: Instant,
    cancelled: Option<&AtomicBool>,
) -> io::Result<ExitStatus> {
    loop {
        match check_operation(deadline, cancelled).and_then(|_| child.try_wait()) {
            Ok(Some(status)) => return Ok(status),
            Ok(None) => thread::sleep(Duration::from_millis(10)),
            Err(error) => {
                child.stop();
                return Err(error);
            }
        }
    }
}

fn check_operation(deadline: Instant, cancelled: Option<&AtomicBool>) -> io::Result<()> {
    if cancelled.is_some_and(|flag| flag.load(Ordering::Acquire)) {
        return Err(io::Error::from(io::ErrorKind::Interrupted));
    }
    if Instant::now() >= deadline {
        return Err(io::Error::new(
            io::ErrorKind::TimedOut,
            "Report projection timed out",
        ));
    }
    Ok(())
}

fn invalid_report() -> io::Error {
    io::Error::new(
        io::ErrorKind::InvalidData,
        "Unable to read the selected report",
    )
}

fn pipe_error() -> io::Error {
    io::Error::other("Report projection pipe stopped")
}
