//! An opt-in record of every call Explorer makes into the menu, for finding
//! out why an entry doesn't show.
//!
//! The menu can't show an error inside Explorer, and when it decides to hide
//! there's nothing to see. Set the `SCRIMP_SHELL_LOG` environment variable
//! to a file's path, for the process that builds the menu, and each call is
//! appended there with what Scrimp answered. Unset, it costs one lookup.

use std::io::Write;

/// Appends one line, built only when tracing is on.
pub(crate) fn trace(line: impl FnOnce() -> String) {
    let Some(path) = std::env::var_os("SCRIMP_SHELL_LOG") else {
        return;
    };
    if let Ok(mut file) = std::fs::OpenOptions::new().create(true).append(true).open(path) {
        let _ = writeln!(file, "{} {}", std::process::id(), line());
    }
}
