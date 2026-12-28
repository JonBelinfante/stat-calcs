//! The server binary, run as a program.

use std::process::Command;

/// The binary serves nothing yet, so it ends at once, successfully and silently.
#[test]
fn starts_and_ends_cleanly() {
    let run = Command::new(env!("CARGO_BIN_EXE_stats-server")).output();
    assert!(run.is_ok_and(|output| {
        output.status.success() && output.stdout.is_empty() && output.stderr.is_empty()
    }));
}
