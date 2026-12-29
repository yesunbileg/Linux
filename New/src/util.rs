//! Small std-only primitives shared by every module.

use std::fs::{self, File, OpenOptions};
use std::io::{self, Write};
use std::os::fd::AsRawFd;
use std::os::unix::fs::{OpenOptionsExt, PermissionsExt};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

pub type Result<T> = std::result::Result<T, String>;

/// Attach context to any displayable error.
pub trait Context<T> {
    fn ctx(self, what: &str) -> Result<T>;
}

impl<T, E: std::fmt::Display> Context<T> for std::result::Result<T, E> {
    fn ctx(self, what: &str) -> Result<T> {
        self.map_err(|e| format!("{what}: {e}"))
    }
}

pub fn home() -> PathBuf {
    PathBuf::from(std::env::var_os("HOME").unwrap_or_else(|| "/".into()))
}

fn xdg(var: &str, fallback: &str) -> PathBuf {
    match std::env::var_os(var) {
        Some(v) if Path::new(&v).is_absolute() => PathBuf::from(v),
        _ => home().join(fallback),
    }
}

pub fn config_dir() -> PathBuf {
    xdg("XDG_CONFIG_HOME", ".config").join("yesko")
}

pub fn data_dir() -> PathBuf {
    xdg("XDG_DATA_HOME", ".local/share").join("yesko")
}

pub fn runtime_base() -> PathBuf {
    match std::env::var_os("XDG_RUNTIME_DIR") {
        Some(v) if Path::new(&v).is_absolute() => PathBuf::from(v),
        // SAFETY: getuid has no preconditions.
        _ => PathBuf::from(format!("/run/user/{}", unsafe { libc::getuid() })),
    }
}

/// Private per-user scratch directory (tmpfs on a systemd session).
pub fn runtime_dir() -> Result<PathBuf> {
    let dir = runtime_base().join("yesko");
    fs::create_dir_all(&dir).ctx("create runtime directory")?;
    fs::set_permissions(&dir, fs::Permissions::from_mode(0o700)).ctx("secure runtime directory")?;
    Ok(dir)
}

/// Crash-safe replace: write a sibling, fsync, rename.
pub fn atomic_write(path: &Path, data: &[u8], mode: u32) -> Result<()> {
    let parent = path.parent().ok_or("path has no parent")?;
    fs::create_dir_all(parent).ctx("create directory")?;
    let name = path
        .file_name()
        .and_then(|n| n.to_str())
        .ok_or("invalid file name")?;
    let tmp = parent.join(format!(".{name}.{}", std::process::id()));
    let write = || -> io::Result<()> {
        let mut file = OpenOptions::new()
            .write(true)
            .create_new(true)
            .mode(mode)
            .open(&tmp)?;
        file.write_all(data)?;
        file.set_permissions(fs::Permissions::from_mode(mode))?;
        file.sync_all()?;
        fs::rename(&tmp, path)
    };
    write().map_err(|e| {
        let _ = fs::remove_file(&tmp);
        format!("write {}: {e}", path.display())
    })
}

/// Advisory lock released automatically when dropped (or when the process dies).
pub struct Lock(#[allow(dead_code)] File);

impl Lock {
    pub fn try_acquire(name: &str) -> Result<Option<Lock>> {
        Self::flock(name, libc::LOCK_EX | libc::LOCK_NB)
    }

    pub fn acquire(name: &str) -> Result<Lock> {
        Self::flock(name, libc::LOCK_EX)?.ok_or_else(|| "lock unavailable".into())
    }

    fn flock(name: &str, op: i32) -> Result<Option<Lock>> {
        Self::at(&runtime_dir()?.join(format!("{name}.lock")), op)
    }

    fn at(path: &Path, op: i32) -> Result<Option<Lock>> {
        let file = OpenOptions::new()
            .create(true)
            .truncate(false)
            .write(true)
            .mode(0o600)
            .open(path)
            .ctx("open lock")?;
        // SAFETY: the descriptor is owned by `file` for the duration of the call.
        if unsafe { libc::flock(file.as_raw_fd(), op) } == 0 {
            return Ok(Some(Lock(file)));
        }
        let error = io::Error::last_os_error();
        if error.kind() == io::ErrorKind::WouldBlock {
            Ok(None)
        } else {
            Err(format!("lock {}: {error}", path.display()))
        }
    }
}

/// For forked long-lived children: `flock` belongs to the open file
/// description, so an inherited descriptor would keep the lock forever.
pub fn close_lock_descriptors() {
    let locks: Vec<i32> = fs::read_dir("/proc/self/fd")
        .into_iter()
        .flatten()
        .flatten()
        .filter(|e| fs::read_link(e.path()).is_ok_and(|t| t.extension().is_some_and(|x| x == "lock")))
        .filter_map(|e| e.file_name().to_str()?.parse().ok())
        .collect();
    for fd in locks {
        // SAFETY: only called in a forked child that never touches these again.
        unsafe { libc::close(fd) };
    }
}

pub fn which(program: &str) -> Option<PathBuf> {
    std::env::split_paths(&std::env::var_os("PATH")?)
        .map(|dir| dir.join(program))
        .find(|p| fs::metadata(p).is_ok_and(|m| m.is_file() && m.permissions().mode() & 0o111 != 0))
}

/// Run to completion without a shell; stdout on success, stderr in the error.
pub fn run(program: &str, args: &[&str]) -> Result<String> {
    let out = Command::new(program)
        .args(args)
        .stdin(Stdio::null())
        .output()
        .ctx(&format!("run {program}"))?;
    if out.status.success() {
        return Ok(String::from_utf8_lossy(&out.stdout).into_owned());
    }
    let err = String::from_utf8_lossy(&out.stderr);
    let msg = if err.trim().is_empty() {
        String::from_utf8_lossy(&out.stdout)
    } else {
        err
    };
    Err(format!("{program} failed ({}): {}", out.status, msg.trim()))
}

/// Best effort desktop notification; never fails the caller.
pub fn notify(summary: &str, body: &str) {
    let _ = Command::new("notify-send")
        .args(["--app-name=YESKO", "--", summary, body])
        .stdin(Stdio::null())
        .status();
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_lingering_child_does_not_keep_the_lock() {
        let path = std::env::current_dir()
            .unwrap()
            .join(format!("target/test-{}.lock", std::process::id()));
        let lock = Lock::at(&path, libc::LOCK_EX).unwrap().unwrap();
        let mut pipe = [0; 2];
        // SAFETY: plain pipe/fork; the child only closes, writes and sleeps.
        unsafe {
            assert_eq!(libc::pipe(pipe.as_mut_ptr()), 0);
            let child = libc::fork();
            assert!(child >= 0);
            if child == 0 {
                close_lock_descriptors();
                libc::write(pipe[1], b"x".as_ptr().cast(), 1);
                libc::sleep(10);
                libc::_exit(0);
            }
            let mut byte = 0u8;
            libc::read(pipe[0], (&raw mut byte).cast(), 1);
            drop(lock);
            let again = Lock::at(&path, libc::LOCK_EX | libc::LOCK_NB).unwrap();
            libc::kill(child, libc::SIGKILL);
            libc::waitpid(child, std::ptr::null_mut(), 0);
            assert!(again.is_some());
        }
    }
}
