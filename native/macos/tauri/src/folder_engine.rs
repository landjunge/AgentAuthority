use std::io::{self, Read};
use std::os::fd::AsRawFd;
use std::path::Path;
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::thread;
use std::time::{Duration, Instant};

use crate::child_processes::ChildProcesses;

const MAX_REPORT_BYTES: usize = 8 * 1024 * 1024;
const MAX_DIAGNOSTIC_BYTES: usize = 64 * 1024;
const BOOTSTRAP: &str = "import sys,runpy;sys.path.insert(0,sys.argv.pop(1));runpy.run_module('agent_authority',run_name='__main__')";

pub fn valid_source_id(source_id: &str) -> bool {
    let bytes = source_id.as_bytes();
    bytes.len() <= 128
        && bytes.first().is_some_and(u8::is_ascii_alphanumeric)
        && bytes
            .iter()
            .all(|byte| byte.is_ascii_alphanumeric() || b"_.-".contains(byte))
}

pub fn check_operation(deadline: Instant, cancelled: &AtomicBool) -> io::Result<()> {
    if cancelled.load(Ordering::Acquire) {
        return Err(io::Error::from(io::ErrorKind::Interrupted));
    }
    if Instant::now() >= deadline {
        return Err(io::Error::from(io::ErrorKind::TimedOut));
    }
    Ok(())
}

pub fn inspect(
    processes: &ChildProcesses,
    executable: &Path,
    engine: &Path,
    folder: &Path,
    source_id: &str,
    deadline: Instant,
    cancelled: &AtomicBool,
) -> io::Result<Vec<u8>> {
    if !valid_source_id(source_id) || !folder.is_absolute() {
        return Err(io::Error::from(io::ErrorKind::InvalidInput));
    }
    check_operation(deadline, cancelled)?;
    let mut command = Command::new(executable);
    command
        .env_clear()
        .env("PATH", "/usr/bin:/bin")
        .env("LANG", "en_US.UTF-8")
        .args(["-I", "-B", "-X", "utf8", "-c", BOOTSTRAP])
        .arg(engine)
        .args(["inspect", "--source", "json-directory", "--input"])
        .arg(folder)
        .args([
            "--source-id",
            source_id,
            "--format",
            "json",
            "--limit",
            "100",
        ])
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());
    let mut child = processes.spawn(&mut command)?;
    let mut output = child.stdout.take().expect("piped Engine output");
    let mut errors = child.stderr.take().expect("piped Engine diagnostics");
    nonblocking(&output)?;
    nonblocking(&errors)?;
    let mut report = Vec::new();
    let mut diagnostics = Vec::new();
    let mut output_end = false;
    let mut error_end = false;
    loop {
        check_operation(deadline, cancelled)?;
        let output_read = read_pipe(&mut output, &mut report, MAX_REPORT_BYTES, &mut output_end)?;
        let error_read = read_pipe(
            &mut errors,
            &mut diagnostics,
            MAX_DIAGNOSTIC_BYTES,
            &mut error_end,
        )?;
        if output_end && error_end {
            if let Some(status) = child.try_wait()? {
                // The Engine reports incomplete reads with exit 2 and a valid neutral report.
                return match status.code() {
                    Some(0 | 2) if !report.is_empty() => Ok(report),
                    _ => Err(io::Error::from(io::ErrorKind::InvalidData)),
                };
            }
        }
        if !output_read && !error_read {
            thread::sleep(Duration::from_millis(10));
        }
    }
}

fn nonblocking(pipe: &impl AsRawFd) -> io::Result<()> {
    let fd = pipe.as_raw_fd();
    // Both descriptors are owned child pipes, used on this worker only.
    let flags = unsafe { libc::fcntl(fd, libc::F_GETFL) };
    if flags < 0 || unsafe { libc::fcntl(fd, libc::F_SETFL, flags | libc::O_NONBLOCK) } < 0 {
        return Err(io::Error::last_os_error());
    }
    Ok(())
}

fn read_pipe(
    reader: &mut impl Read,
    destination: &mut Vec<u8>,
    limit: usize,
    ended: &mut bool,
) -> io::Result<bool> {
    if *ended {
        return Ok(false);
    }
    let mut buffer = [0; 16 * 1024];
    match reader.read(&mut buffer) {
        Ok(0) => {
            *ended = true;
            Ok(false)
        }
        Ok(count) if destination.len() + count <= limit => {
            destination.extend_from_slice(&buffer[..count]);
            Ok(true)
        }
        Ok(_) => Err(io::Error::from(io::ErrorKind::FileTooLarge)),
        Err(error)
            if matches!(
                error.kind(),
                io::ErrorKind::WouldBlock | io::ErrorKind::Interrupted
            ) =>
        {
            Ok(false)
        }
        Err(error) => Err(error),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn source_id_uses_the_engine_token_contract() {
        for id in ["x", "source.1-_", "0"] {
            assert!(valid_source_id(id));
        }
        for id in ["", ".", "../Source", "ä", "--input", "x\n", "x\\y"] {
            assert!(!valid_source_id(id));
        }
        assert!(valid_source_id(&"x".repeat(128)));
        assert!(!valid_source_id(&"x".repeat(129)));
    }

    #[test]
    fn an_output_cap_is_detected_before_adding_bytes() {
        let mut destination = vec![1, 2];
        let limit = destination.len() + 1;
        let mut reader = &b"abc"[..];
        assert_eq!(
            read_pipe(&mut reader, &mut destination, limit, &mut false)
                .unwrap_err()
                .kind(),
            io::ErrorKind::FileTooLarge
        );
        assert_eq!(destination, vec![1, 2]);
    }
}
