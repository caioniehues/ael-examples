# Foundation crates: procedural macros, shared utilities, and performance timing.

import ael
import ael.impl
import ael.ref
import ext

# ===================================================================
# macros
# ===================================================================

ael.Component("macros") {
    title = "Procedural macros"
    parent = ref.component("foundation")
    runtime = "proc_macro_crate"
    statement = "Compile-time procedural macros (`#[func]`, `#[ty]`, `#[elem]`, `#[scope]`, `cast!`, `#[derive(Cast)]`, `#[time]`) that generate Typst runtime reflection, casting, element storage, and timing wrappers."
    forbids = [
        ael.Forbid(ref.component("utils")) { reason = "typst-macros is a standalone proc-macro crate with zero workspace dependencies so rustc compiles it first." }
        ael.Forbid(ref.component("timing")) { reason = "typst-macros emits `typst_timing::TimingScope` tokens at macro expansion sites without depending on typst-timing at compile time." }
    ]
}

impl.Bind(ref.component("macros")) {
    owns = [impl.glob("crates/typst-macros/**", purpose = "Procedural macros for Typst functions, types, elements, scopes, casting, and timing.")]
    code = [
        impl.symbol("func", file = "crates/typst-macros/src/lib.rs", purpose = "Generates `NativeFunction` metadata and argument parsing for native Rust functions.")
        impl.symbol("elem", file = "crates/typst-macros/src/lib.rs", purpose = "Generates `NativeElement` definitions, field accessors, and style-chain hooks.")
        impl.symbol("ty", file = "crates/typst-macros/src/lib.rs", purpose = "Generates `NativeType` definitions and reflection metadata.")
        impl.symbol("cast", file = "crates/typst-macros/src/lib.rs", purpose = "Generates `Reflect`, `FromValue`, and `IntoValue` implementations.")
        impl.symbol("time", file = "crates/typst-macros/src/lib.rs", purpose = "Wraps a function body in a `TimingScope` (omitted on wasm32).")
    ]
}

# ===================================================================
# utils
# ===================================================================

ael.Component("utils") {
    title = "Utilities"
    parent = ref.component("foundation")
    runtime = "in_process_rust_crate"
    statement = "Shared low-level types and helpers: `LazyHash`, `HashLock`, `Protected`, `PicoStr` interner, `SmallBitSet`, `BitSet`, `Deferred`, `Scalar`, and version metadata."
    description = "Splits dependencies behind the `full` feature so `typst-syntax` and `typst-cli`'s build script can depend on the lean subset."
    forbids = [
        ael.Forbid(ref.component("macros")) { reason = "typst-utils is a leaf crate with zero workspace dependencies." }
        ael.Forbid(ref.component("timing")) { reason = "typst-utils stays independent of performance tracing so both can sit at the bottom of the crate graph." }
    ]
    preserves = [ref.invariant("pico_exceptions_sorted_and_disjoint")]
}

impl.Bind(ref.component("utils")) {
    owns = [impl.glob("crates/typst-utils/**", purpose = "Hashing, bitsets, string interning, numeric types, and deferred evaluation helpers.")]
    code = [
        impl.symbol("Protected", file = "crates/typst-utils/src/protected.rs", purpose = "Wrapper requiring an explicit justification string at every access site.")
        impl.symbol("LazyHash", file = "crates/typst-utils/src/hash.rs", purpose = "Caches a value's 128-bit hash on first computation for cheap comemo keying.")
        impl.symbol("PicoStr", file = "crates/typst-utils/src/pico.rs", purpose = "8-byte null-optimized interned string using inline 5-bit bitcode, a sorted exception table, or a global interner.")
    ]
}

ext.CargoFeature(ref.component("utils"), "feature_full") {
    title = "Full utilities feature"
    cargo_feature = "full"
    in_default_set = True
    set_at = "compile"
    values = ["off", "on"]
    default = "on"
    enables = ["dep:libm", "dep:once_cell", "dep:rayon", "dep:smallvec", "dep:thin-vec"]
    statement = "Enables bitsets, `PicoStr`, `Protected`, `Deferred`, `Scalar`, and collection helpers; disabled by `typst-syntax` and `typst-cli`'s build script to stay lean."
}

impl.Bind(ref.component("utils").config("feature_full")) {
    code = [impl.file("crates/typst-utils/Cargo.toml", purpose = "Defines `default = [\"full\"]` and lists the optional dependencies behind `full`.")]
}

ael.State(ref.component("utils"), "pico_interner") {
    title = "PicoStr global interner"
    form = "store"
    persistence = "memory"
    access = "shared_write"
    concurrency = "rwlock"
    statement = "Process-wide `LazyLock<RwLock<Interner>>` mapping runtime-interned strings that do not fit inline bitcode or `exceptions::LIST` to leaked `&'static str` entries."
    preserves = [ref.invariant("pico_exceptions_sorted_and_disjoint")]
}

impl.Bind(ref.component("utils").state("pico_interner")) {
    code = [impl.symbol("INTERNER", file = "crates/typst-utils/src/pico.rs", purpose = "Global runtime string interner table.")]
}

ael.Operation(ref.component("utils"), "intern_pico_str") {
    title = "Intern PicoStr"
    statement = "Encodes short ASCII identifiers inline in 60 bits, looks up compile-time exceptions by binary search, or inserts into the global `INTERNER` table, producing an 8-byte `PicoStr`."
    reads = [ref.component("utils").state("pico_interner")]
    writes = [ref.component("utils").state("pico_interner")]
    post = [
        "Compile-time `PicoStr::constant` and runtime `PicoStr::intern` produce equal handles for the same string."
        "`PicoStr::resolve` round-trips back to the original UTF-8 string."
    ]
    preserves = [ref.invariant("pico_exceptions_sorted_and_disjoint")]
}

impl.Bind(ref.component("utils").operation("intern_pico_str")) {
    code = [
        impl.symbol("PicoStr::intern", file = "crates/typst-utils/src/pico.rs", purpose = "Runtime interning with bitcode and exception fast paths.")
        impl.symbol("PicoStr::constant", file = "crates/typst-utils/src/pico.rs", purpose = "Compile-time interning for inline strings and listed exceptions.")
        impl.symbol("PicoStr::resolve", file = "crates/typst-utils/src/pico.rs", purpose = "Decodes inline bitcode or indexes into static/runtime tables.")
    ]
    verified_by = [
        impl.symbol("test_pico_str", purpose = "Checks equality between compile-time and runtime handles and round-trip decoding.")
        impl.symbol("test_exception_find", purpose = "Verifies binary search finds every entry in `exceptions::LIST`.")
    ]
}

ael.Invariant("pico_exceptions_sorted_and_disjoint") {
    title = "PicoStr exceptions sorted and non-bitcode"
    category = "consistency"
    statement = "Every entry in `pico::exceptions::LIST` is strictly sorted for binary search and cannot be encoded with inline bitcode, so compile-time and runtime interning never produce two distinct IDs for the same string."
    scope = [ref.component("utils")]
}

impl.Bind(ref.invariant("pico_exceptions_sorted_and_disjoint")) {
    verified_by = [
        impl.symbol("test_exceptions_sorted", purpose = "Asserts `exceptions::LIST` is strictly sorted.")
        impl.symbol("test_exceptions_not_bitcode_encodable", purpose = "Asserts no exception string can also be encoded with bitcode.")
    ]
}

# ===================================================================
# timing
# ===================================================================

ael.Component("timing") {
    title = "Performance timing"
    parent = ref.component("foundation")
    runtime = "in_process_rust_crate"
    statement = "Low-overhead global event recorder (`TimingScope`, `timed!`) that collects scoped start/end timestamps across threads and exports Chrome Trace JSON."
    forbids = [
        ael.Forbid(ref.component("utils")) { reason = "typst-timing is a leaf crate with zero workspace dependencies." }
        ael.Forbid(ref.component("macros")) { reason = "typst-timing sits below every instrumented crate, including typst-syntax." }
    ]
    preserves = [ref.invariant("timing_export_releases_lock_before_callback")]
}

impl.Bind(ref.component("timing")) {
    owns = [impl.glob("crates/typst-timing/**", purpose = "Global timing scope recorder and Chrome Trace JSON exporter.")]
    code = [
        impl.symbol("TimingScope", file = "crates/typst-timing/src/lib.rs", purpose = "RAII guard pushing Start on construction and End on Drop when timing is enabled.")
        impl.symbol("export_json", file = "crates/typst-timing/src/lib.rs", purpose = "Drains recorded events and writes Chrome Trace JSON.")
    ]
}

ext.CargoFeature(ref.component("timing"), "feature_wasm") {
    title = "WASM performance clock feature"
    cargo_feature = "wasm"
    in_default_set = False
    set_at = "compile"
    values = ["off", "on"]
    default = "off"
    enables = ["dep:web-sys"]
    statement = "Uses the browser `Performance` clock on `wasm32` targets instead of returning zero timestamps."
}

impl.Bind(ref.component("timing").config("feature_wasm")) {
    code = [impl.file("crates/typst-timing/Cargo.toml", purpose = "Declares the optional `wasm` feature pulling in `web-sys`.")]
}

ael.State(ref.component("timing"), "event_recorder") {
    title = "Global event recorder"
    form = "log"
    persistence = "memory"
    access = "shared_write"
    concurrency = "mutex"
    statement = "Process-wide `ENABLED: AtomicBool` flag and `EVENTS: Mutex<Vec<Event>>` buffer recording scope start and end events with per-thread IDs."
    phases = ["disabled", "recording"]
    transitions = [
        ael.Transition {
            from = "disabled"
            to = "recording"
            via = [ref.component("timing").operation("record_scope")]
            condition = "`enable()` flips `ENABLED` to true so new `TimingScope` guards push events."
        }
        ael.Transition {
            from = "recording"
            to = "disabled"
            via = [ref.component("timing").operation("export_chrome_trace")]
            condition = "`disable()` stops recording and `export_json` / `clear` drains the event buffer."
        }
    ]
    preserves = [ref.invariant("timing_export_releases_lock_before_callback")]
}

impl.Bind(ref.component("timing").state("event_recorder")) {
    code = [
        impl.symbol("ENABLED", file = "crates/typst-timing/src/lib.rs", purpose = "Relaxed atomic toggle gating event recording.")
        impl.symbol("EVENTS", file = "crates/typst-timing/src/lib.rs", purpose = "Mutex-guarded vector of recorded start/end events.")
    ]
}

ael.Operation(ref.component("timing"), "record_scope") {
    title = "Record timing scope"
    statement = "Constructs a `TimingScope` when `ENABLED` is set, pushing a `Start` event immediately and an `End` event on drop with an optional raw `NonZeroU64` span."
    reads = [ref.component("timing").state("event_recorder")]
    writes = [ref.component("timing").state("event_recorder")]
    post = ["When `ENABLED` is false, returns `None` without locking `EVENTS` or reading the clock."]
}

impl.Bind(ref.component("timing").operation("record_scope")) {
    code = [
        impl.symbol("enable", file = "crates/typst-timing/src/lib.rs", purpose = "Enables global timing recording.")
        impl.symbol("disable", file = "crates/typst-timing/src/lib.rs", purpose = "Disables global timing recording.")
        impl.symbol("TimingScope::with_span", file = "crates/typst-timing/src/lib.rs", purpose = "Checks `is_enabled()` before pushing a Start event.")
    ]
}

ael.Operation(ref.component("timing"), "export_chrome_trace") {
    title = "Export Chrome trace JSON"
    statement = "Takes ownership of all recorded events out of `EVENTS`, resolves raw span numbers via the caller's callback, and writes Chrome Trace JSON."
    reads = [ref.component("timing").state("event_recorder")]
    writes = [ref.component("timing").state("event_recorder")]
    post = [
        "`EVENTS` is emptied and its mutex is released before the `source` callback runs."
        "Timestamps are serialized in microseconds relative to the first event."
    ]
    errors = {
        SerializeError = "Writing or serializing an event to the output writer failed."
    }
    preserves = [ref.invariant("timing_export_releases_lock_before_callback")]
}

impl.Bind(ref.component("timing").operation("export_chrome_trace")) {
    code = [impl.symbol("export_json", file = "crates/typst-timing/src/lib.rs", purpose = "Drains `EVENTS` via `std::mem::take` before invoking `source` and writing JSON.")]
}

ael.Invariant("timing_export_releases_lock_before_callback") {
    title = "Timing export unlocks before span resolution"
    category = "liveness"
    statement = "`export_json` drains `EVENTS` with `std::mem::take` and drops the mutex guard before invoking the caller's `source` callback, preventing deadlock if span resolution triggers timed code."
    scope = [ref.component("timing")]
}

ael.Decision("raw_span_in_timing") {
    title = "Raw NonZeroU64 spans in typst-timing"
    statement = "`TimingScope::with_span` accepts `Option<NonZeroU64>` instead of `typst_syntax::Span`, and callers decode raw spans during `export_json`."
    rationale = "`typst-syntax` depends on `typst-timing` to instrument parsing; importing `typst-syntax` from `typst-timing` would create a crate cycle."
    governs = [ref.component("timing"), ref.component("syntax")]
    rejected_alternatives = {
        depend_on_syntax = "Depending on `typst-syntax` for `Span` would prevent `typst-syntax` from using `typst-timing`."
    }
}
