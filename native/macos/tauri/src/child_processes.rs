use std::collections::HashMap;
use std::io;
use std::process::{Child, ChildStderr, ChildStdin, ChildStdout, Command, ExitStatus};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};

#[derive(Clone, Default)]
pub(crate) struct ChildProcesses(Arc<Mutex<Registry>>);

#[derive(Default)]
struct Registry {
    closed: bool,
    next_id: u64,
    running: HashMap<u64, Child>,
}

pub(crate) struct OwnedChild {
    processes: ChildProcesses,
    id: u64,
    pub(crate) stdin: Option<ChildStdin>,
    pub(crate) stdout: Option<ChildStdout>,
    pub(crate) stderr: Option<ChildStderr>,
}

impl ChildProcesses {
    fn registry(&self) -> MutexGuard<'_, Registry> {
        self.0.lock().unwrap_or_else(PoisonError::into_inner)
    }

    pub(crate) fn spawn(&self, command: &mut Command) -> io::Result<OwnedChild> {
        // Spawn and registration share the same gate as shutdown.
        let mut registry = self.registry();
        if registry.closed {
            return Err(io::Error::from(io::ErrorKind::Interrupted));
        }
        let mut child = command.spawn()?;
        let id = registry.next_id;
        registry.next_id += 1;
        let owned = OwnedChild {
            processes: self.clone(),
            id,
            stdin: child.stdin.take(),
            stdout: child.stdout.take(),
            stderr: child.stderr.take(),
        };
        registry.running.insert(id, child);
        Ok(owned)
    }

    pub(crate) fn shutdown(&self) {
        let children = {
            let mut registry = self.registry();
            registry.closed = true;
            std::mem::take(&mut registry.running)
        };
        for (_, child) in children {
            stop_child(child);
        }
    }
}

impl OwnedChild {
    pub(crate) fn try_wait(&mut self) -> io::Result<Option<ExitStatus>> {
        self.processes
            .registry()
            .running
            .get_mut(&self.id)
            .ok_or_else(|| io::Error::from(io::ErrorKind::Interrupted))?
            .try_wait()
    }

    pub(crate) fn stop(&mut self) {
        // Keep ownership serialized until this child is reaped or shutdown has taken it.
        let mut registry = self.processes.registry();
        if let Some(child) = registry.running.remove(&self.id) {
            stop_child(child);
        }
    }
}

impl Drop for OwnedChild {
    fn drop(&mut self) {
        self.stop();
    }
}

fn stop_child(mut child: Child) {
    if matches!(child.try_wait(), Ok(Some(_))) {
        return;
    }
    let _ = child.kill();
    let _ = child.wait();
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sleep_command() -> Command {
        let mut command = Command::new("/bin/sleep");
        command.arg("30");
        command
    }

    fn child_pid(child: &OwnedChild) -> libc::pid_t {
        child.processes.registry().running[&child.id].id() as libc::pid_t
    }

    fn assert_reaped(pid: libc::pid_t) {
        let mut status = 0;
        // The PID came from our test's own Child. WNOHANG never waits on or signals it.
        let result = unsafe { libc::waitpid(pid, &mut status, libc::WNOHANG) };
        assert_eq!(result, -1);
        assert_eq!(
            io::Error::last_os_error().raw_os_error(),
            Some(libc::ECHILD)
        );
    }

    #[test]
    fn shutdown_reaps_its_own_children_and_closes_the_spawn_gate() {
        let application = ChildProcesses::default();
        let independent = ChildProcesses::default();
        let mut first = application.spawn(&mut sleep_command()).unwrap();
        let second = application.spawn(&mut sleep_command()).unwrap();
        let mut other = independent.spawn(&mut sleep_command()).unwrap();
        let pids = [child_pid(&first), child_pid(&second)];

        application.shutdown();
        for pid in pids {
            assert_reaped(pid);
        }
        assert_eq!(
            first.try_wait().unwrap_err().kind(),
            io::ErrorKind::Interrupted
        );
        assert_eq!(
            application
                .spawn(&mut sleep_command())
                .err()
                .unwrap()
                .kind(),
            io::ErrorKind::Interrupted
        );
        assert!(other.try_wait().unwrap().is_none());
    }

    #[test]
    fn dropping_a_worker_reaps_its_child_without_closing_the_gate() {
        let application = ChildProcesses::default();
        let first = application.spawn(&mut sleep_command()).unwrap();
        let pid = child_pid(&first);
        drop(first);
        assert_reaped(pid);
        assert!(application
            .spawn(&mut sleep_command())
            .unwrap()
            .try_wait()
            .unwrap()
            .is_none());
    }
}
