// WASI Preview 1 process boundary for a-Shell's `ashell_v1` worker ABI.
use std::ffi::OsStr;
use std::fs::File;
use std::io::{self, Read};
use std::os::fd::{AsRawFd, BorrowedFd, FromRawFd, OwnedFd};

pub fn utf8(value: &OsStr) -> io::Result<&str> {
    value
        .to_str()
        .ok_or_else(|| io::Error::new(io::ErrorKind::InvalidInput, "worker argument is not UTF-8"))
}

#[repr(C)]
struct Slice {
    offset: *const u8,
    length: u32,
}

impl From<&str> for Slice {
    fn from(value: &str) -> Self {
        Self {
            offset: value.as_ptr(),
            length: value.len() as u32,
        }
    }
}

#[repr(C)]
#[derive(Clone, Copy)]
struct Action {
    op: i32,
    source: i32,
    target: i32,
}

#[link(wasm_import_module = "ashell_v1")]
unsafe extern "C" {
    fn process_pipe(pair: *mut i32) -> i32;
    fn process_spawn(
        path: *const u8,
        path_length: u32,
        argv: *const Slice,
        argc: u32,
        env: *const Slice,
        envc: u32,
        actions: *const Action,
        action_count: u32,
        flags: u32,
        child: *mut i32,
    ) -> i32;
    fn process_wait(child: i32, flags: u32, status: *mut i32) -> i32;
    fn process_kill(child: i32, signal: i32) -> i32;
}

fn check(result: i32) -> io::Result<i32> {
    if result < 0 {
        Err(io::Error::from_raw_os_error(-result))
    } else {
        Ok(result)
    }
}

struct Child(i32);

impl Child {
    fn spawn(program: &str, args: &[&str], actions: &[Action]) -> io::Result<Self> {
        let arguments = std::iter::once(program).chain(args.iter().copied());
        if program.is_empty() || arguments.clone().any(|arg| arg.as_bytes().contains(&0)) {
            return Err(io::Error::new(
                io::ErrorKind::InvalidInput,
                "invalid command argv",
            ));
        }
        let argv: Vec<_> = arguments.map(Slice::from).collect();
        let environment = std::env::vars_os()
            .map(|(key, value)| Ok(format!("{}={}", utf8(&key)?, utf8(&value)?)))
            .collect::<io::Result<Vec<_>>>()?;
        let env: Vec<_> = environment
            .iter()
            .map(|entry| Slice::from(entry.as_str()))
            .collect();
        let mut pid = -1;
        // The host copies argv/environment and duplicates selected descriptors before returning.
        check(unsafe {
            process_spawn(
                program.as_ptr(),
                program.len() as u32,
                argv.as_ptr(),
                argv.len() as u32,
                env.as_ptr(),
                env.len() as u32,
                actions.as_ptr(),
                actions.len() as u32,
                1, // SEARCH_PATH; forward the current guest environment, including RGA_CONFIG.
                &mut pid,
            )
        })?;
        if pid <= 0 {
            return Err(io::Error::other("worker returned an invalid PID"));
        }
        Ok(Self(pid))
    }

    fn wait(&mut self) -> io::Result<i32> {
        let mut status = 0;
        let pid = check(unsafe { process_wait(self.0, 0, &mut status) })?;
        if pid != self.0 {
            return Err(io::Error::other("worker returned the wrong PID"));
        }
        self.0 = 0;
        let signal = status & 0x7f;
        Ok(if signal == 0 {
            (status >> 8) & 0xff
        } else {
            128 + signal
        })
    }
}

impl Drop for Child {
    fn drop(&mut self) {
        if self.0 > 0 {
            // Search can close a preprocessor early (for example, rg -m 1).
            unsafe { process_kill(self.0, 15) };
            let _ = self.wait();
        }
    }
}

/// Run a worker with the guest's inherited streams and return its exit code.
pub fn run(program: &str, args: &[&str]) -> io::Result<i32> {
    Child::spawn(program, args, &[])?.wait()
}

/// Stream a worker's stdout, reporting a nonzero child exit when it reaches EOF.
/// An optional input descriptor must be open when `capture` is called.
pub fn capture(
    program: &str,
    args: &[&str],
    stdin: Option<BorrowedFd<'_>>,
) -> io::Result<WorkerReader> {
    let mut fds = [-1; 2];
    check(unsafe { process_pipe(fds.as_mut_ptr()) })?;
    // Successful process_pipe transfers both valid Preview 1 FD slots to us.
    let read = unsafe { File::from_raw_fd(fds[0]) };
    let write = unsafe { OwnedFd::from_raw_fd(fds[1]) };
    let stdout = Action {
        op: 1,
        source: fds[1],
        target: 1,
    }; // DUP2
    let mut actions = [stdout; 2];
    let count = if let Some(fd) = stdin {
        actions[1] = Action {
            op: 1,
            source: fd.as_raw_fd(),
            target: 0,
        };
        2
    } else {
        1
    };
    let child = Child::spawn(program, args, &actions[..count])?;
    drop(write);
    Ok(WorkerReader { read, child })
}

pub struct WorkerReader {
    read: File,
    child: Child,
}

impl Read for WorkerReader {
    fn read(&mut self, output: &mut [u8]) -> io::Result<usize> {
        if output.is_empty() || self.child.0 == 0 {
            return Ok(0);
        }
        let size = self.read.read(output)?;
        if size == 0 {
            let status = self.child.wait()?;
            if status != 0 {
                return Err(io::Error::other(format!(
                    "worker exited with status {status}"
                )));
            }
        }
        Ok(size)
    }
}
