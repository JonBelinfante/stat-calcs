//! Calculators and conversion for stat-calcs.
//!
//! This crate uses the Rust standard library only (DEP-1). It holds rounding steps and the
//! wide integers they need so far, proven in `proofs/`; later tickets add the calculators
//! and their proofs.

pub mod roots;
pub mod rounding;
pub mod wide;
