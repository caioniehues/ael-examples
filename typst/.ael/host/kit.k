# typst-kit: reusable, feature-gated host building blocks for files, fonts, packages, downloads, watching, diagnostics, timing, and live HTTP preview.

import ael
import ael.impl
import ael.ref
import ext

ael.Component("kit") {
    title = "Host toolkit"
    runtime = "in_process_rust_crate"
    statement = "Feature-gated host building blocks shared by the CLI and third-party integrations: cached `FileStore`, `FontStore`, local and Typst Universe package resolution, HTTPS downloader, file watcher, diagnostics formatter, timer, and live-reload HTTP server."
    description = "Ships with `default = []` so embedders opt in to only the host capabilities and native dependencies they need."
    consumes = [ref.interface("package_registry")]
    satisfies = [ref.requirement("package_imports"), ref.requirement("incremental_recompilation")]
    uses = [
        ael.Use(ref.component("library")) { purpose = "Uses `World` and `FileError`/`PackageError` diagnostics." }
        ael.Use(ref.component("engine")) { purpose = "Uses `SourceDiagnostic`, `Severity`, and `Tracepoint` for diagnostic formatting." }
        ael.Use(ref.component("foundations")) { purpose = "Stores file contents as `Bytes` and provides `Datetime`/`Duration`." }
        ael.Use(ref.component("text")) { purpose = "Populates `FontBook` and lazily loads `Font` faces." }
        ael.Use(ref.component("syntax")) { purpose = "Resolves `FileId`, `VirtualPath`, `Source`, `Span`, and `PackageSpec`." }
        ael.Use(ref.component("utils")) { purpose = "Uses `LazyHash` for `FontBook`." }
        ael.Use(ref.component("timing")) { purpose = "Enables, clears, and exports `typst-timing` traces in `Timer`." }
        ael.Use(ref.component("bundle")) { purpose = "Optional `bundle` feature serves compiled bundles from `HttpServer`." }
        ael.Use(ref.component("host_services")) { purpose = "Optional features use `ureq`/`native-tls`/`openssl`, `notify`, and `tiny_http`." }
    ]
    forbids = [
        ael.Forbid(ref.component("cli")) { reason = "typst-kit is a reusable library consumed by the CLI and third-party hosts, never the reverse." }
        ael.Forbid(ref.component("ide")) { reason = "Host utilities stay independent of IDE analyses." }
        ael.Forbid(ref.component("typst")) { reason = "typst-kit depends only on `typst-library` and `typst-syntax`, avoiding the full compiler pipeline." }
        ael.Forbid(ref.component("eval")) { reason = "Host utilities never invoke the interpreter." }
        ael.Forbid(ref.component("realize")) { reason = "Host utilities never invoke realization." }
        ael.Forbid(ref.component("layout")) { reason = "Host utilities never invoke layout." }
        ael.Forbid(ref.component("html")) { reason = "typst-kit serves already-encoded HTML strings without depending on the HTML compiler." }
        ael.Forbid(ref.component("pdf")) { reason = "typst-kit never depends on paged exporters." }
        ael.Forbid(ref.component("svg")) { reason = "typst-kit never depends on paged exporters." }
        ael.Forbid(ref.component("render")) { reason = "typst-kit never depends on paged exporters." }
        ael.Forbid(ref.component("test_helper")) { reason = "The VS Code test helper is development tooling outside the Rust workspace." }
    ]
    preserves = [ref.invariant("package_store_atomic"), ref.invariant("fs_root_path_containment"), ref.invariant("file_slot_bom_isolated")]
}

impl.Bind(ref.component("kit")) {
    owns = [impl.glob("crates/typst-kit/**", purpose = "FileStore, FontStore, SystemPackages, SystemDownloader, Watcher, HttpServer, Time, Timer, and diagnostics emission.")]
    code = [
        impl.symbol("FileStore", file = "crates/typst-kit/src/files.rs", purpose = "Mutex-guarded file and source cache with stale-source reuse across resets.")
        impl.symbol("FontStore", file = "crates/typst-kit/src/fonts.rs", purpose = "Lazy font face loader paired with a `LazyHash<FontBook>`.")
        impl.symbol("SystemPackages", file = "crates/typst-kit/src/packages.rs", purpose = "Resolves packages in priority order: data dir -> cache dir -> Typst Universe.")
        impl.symbol("FsRoot", file = "crates/typst-kit/src/files.rs", purpose = "Filesystem root directory confining virtual paths.")
        impl.symbol("Watcher", file = "crates/typst-kit/src/watcher.rs", purpose = "Mark-and-sweep notify file watcher with event batching and missing-file polling.")
        impl.symbol("HttpServer", file = "crates/typst-kit/src/server.rs", purpose = "Local live-reloading HTTP server with SSE `/__events` notifications.")
    ]
}

# ===================================================================
# Cargo features (all off by default)
# ===================================================================

ext.CargoFeature(ref.component("kit"), "feature_system_files") {
    title = "System files feature"
    cargo_feature = "system-files"
    in_default_set = False
    set_at = "compile"
    values = ["off", "on"]
    default = "off"
    enables = ["system-packages"]
    statement = "Enables `files::SystemFiles` serving project and package files from standard OS directories."
}

ext.CargoFeature(ref.component("kit"), "feature_system_packages") {
    title = "System packages feature"
    cargo_feature = "system-packages"
    in_default_set = False
    set_at = "compile"
    values = ["off", "on"]
    default = "off"
    enables = ["dep:dirs", "universe-packages"]
    statement = "Enables `packages::SystemPackages` and standard OS data/cache directory discovery."
}

ext.CargoFeature(ref.component("kit"), "feature_universe_packages") {
    title = "Universe packages feature"
    cargo_feature = "universe-packages"
    in_default_set = False
    set_at = "compile"
    values = ["off", "on"]
    default = "off"
    enables = ["dep:flate2", "dep:tar", "dep:fastrand"]
    statement = "Enables `packages::UniversePackages` and atomic `FsPackages::store` archive unpacking."
}

ext.CargoFeature(ref.component("kit"), "feature_system_downloader") {
    title = "System downloader feature"
    cargo_feature = "system-downloader"
    in_default_set = False
    set_at = "compile"
    values = ["off", "on"]
    default = "off"
    enables = ["dep:env_proxy", "dep:native-tls", "dep:ureq", "dep:openssl"]
    statement = "Enables `downloader::SystemDownloader` for HTTPS requests with native TLS and proxy support."
}

ext.CargoFeature(ref.component("kit"), "feature_watcher") {
    title = "File watcher feature"
    cargo_feature = "watcher"
    in_default_set = False
    set_at = "compile"
    values = ["off", "on"]
    default = "off"
    enables = ["dep:notify", "dep:same-file"]
    statement = "Enables `watcher::Watcher` for incremental watch loops."
}

ext.CargoFeature(ref.component("kit"), "feature_http_server") {
    title = "HTTP live-reload server feature"
    cargo_feature = "http-server"
    in_default_set = False
    set_at = "compile"
    values = ["off", "on"]
    default = "off"
    enables = ["dep:tiny_http", "dep:infer", "dep:percent-encoding"]
    statement = "Enables `server::HttpServer` for local live-reloading HTML and bundle previews."
}

ext.CargoFeature(ref.component("kit"), "feature_scan_fonts") {
    title = "Font scanning feature"
    cargo_feature = "scan-fonts"
    in_default_set = False
    set_at = "compile"
    values = ["off", "on"]
    default = "off"
    enables = ["dep:fontdb", "dep:dirs"]
    statement = "Enables system and directory font discovery via `fonts::scan` and `fonts::system`."
}

ext.CargoFeature(ref.component("kit"), "feature_embedded_fonts") {
    title = "Embedded fonts feature"
    cargo_feature = "embedded-fonts"
    in_default_set = False
    set_at = "compile"
    values = ["off", "on"]
    default = "off"
    enables = ["dep:typst-assets"]
    statement = "Enables bundled fonts via `fonts::embedded`."
}

# ===================================================================
# States
# ===================================================================

ael.State(ref.component("kit"), "file_slot_cache") {
    title = "FileSlot cache"
    form = "cache"
    persistence = "memory"
    access = "owner_only"
    concurrency = "mutex"
    statement = "Per-`FileId` slot in `FileStore` tracking whether a file has not been accessed (`Empty(Stale<Source>)`), loaded as raw bytes (`Loaded`), or parsed into a `Source` (`Parsed`)."
    invalidation = "Host calls `FileStore::reset()` between compilations to mark all slots stale while retaining parsed `Source` trees for in-place incremental editing."
    phases = ["empty", "loaded", "parsed"]
    transitions = [
        ael.Transition {
            from = "empty"
            to = "loaded"
            via = [ref.component("kit").operation("load_file")]
            condition = "`FileStore::file` loads raw bytes from the loader, keeping any stale source for later reuse."
        }
        ael.Transition {
            from = "empty"
            to = "parsed"
            via = [ref.component("kit").operation("load_file")]
            condition = "`FileStore::source` loads bytes and parses or edits the stale `Source` in place."
        }
        ael.Transition {
            from = "loaded"
            to = "parsed"
            via = [ref.component("kit").operation("load_file")]
            condition = "`FileStore::source` promotes already-loaded bytes into a `Source`, sharing storage when no UTF-8 BOM is present."
        }
        ael.Transition {
            from = "parsed"
            to = "empty"
            via = [ref.component("kit").operation("load_file")]
            condition = "`FileStore::reset` transitions every slot back to `Empty`, retaining the parsed `Source` as `Stale` for in-place incremental editing."
        }
        ael.Transition {
            from = "loaded"
            to = "empty"
            via = [ref.component("kit").operation("load_file")]
            condition = "`FileStore::reset` clears loaded-only slots so the next compilation reloads them."
        }
    ]
    preserves = [ref.invariant("file_slot_bom_isolated")]
}

impl.Bind(ref.component("kit").state("file_slot_cache")) {
    code = [
        impl.symbol("FileSlot", file = "crates/typst-kit/src/files.rs", purpose = "Three-state slot machine (`Empty`, `Loaded`, `Parsed`) backing `FileStore`.")
        impl.symbol("FileStore::reset", file = "crates/typst-kit/src/files.rs", purpose = "Marks all slots stale between watch compilations.")
    ]
}

ael.State(ref.component("kit"), "watcher_state") {
    title = "Watcher dependency set"
    form = "store"
    persistence = "memory"
    access = "owner_only"
    concurrency = "single_owner"
    statement = "Mark-and-sweep map of currently watched existing paths plus a set of missing dependency paths polled every 300ms."
    phases = ["idle", "watching", "batching"]
    transitions = [
        ael.Transition {
            from = "idle"
            to = "watching"
            via = [ref.component("kit").operation("watch_dependencies")]
            condition = "`Watcher::update` watches new paths, unwatches stale paths, and records missing paths."
        }
        ael.Transition {
            from = "watching"
            to = "batching"
            via = [ref.component("kit").operation("watch_dependencies")]
            condition = "`Watcher::wait` receives a relevant filesystem event and batches follow-up events for up to 100ms (capped at 500ms)."
        }
        ael.Transition {
            from = "batching"
            to = "idle"
            via = [ref.component("kit").operation("watch_dependencies")]
            condition = "Batch window finishes or a missing path appears; `wait` returns so the caller recompiles."
        }
    ]
}

impl.Bind(ref.component("kit").state("watcher_state")) {
    code = [impl.symbol("Watcher", file = "crates/typst-kit/src/watcher.rs", purpose = "Holds `watched`, `missing`, and the `notify` receiver.")]
}

ael.State(ref.component("kit"), "http_server_bucket") {
    title = "HTTP live-reload router bucket"
    form = "model"
    persistence = "memory"
    access = "shared_write"
    concurrency = "mutex"
    statement = "Mutex + Condvar `Bucket<Router>` holding the active HTML or bundle route handler; swapping it wakes all blocked `/__events` SSE streams."
}

impl.Bind(ref.component("kit").state("http_server_bucket")) {
    code = [impl.symbol("Bucket", file = "crates/typst-kit/src/server.rs", purpose = "Mutex + Condvar notifying SSE clients on `put`.")]
}

# ===================================================================
# Operations
# ===================================================================

ext.PhaseOp(ref.component("kit"), "load_file") {
    title = "Load and cache file"
    phase = "host"
    input_repr = "FileId"
    output_repr = "Source | Bytes"
    world_access = "direct_host"
    failure_mode = "host_error"
    statement = "Serves a `FileId` as raw `Bytes` or a parsed `Source` through `FileStore`, reusing stale sources in place after `reset()` and confining filesystem paths inside `FsRoot`."
    reads = [ref.component("kit").state("file_slot_cache")]
    writes = [ref.component("kit").state("file_slot_cache")]
    post = [
        "Repeated calls for the same `FileId` before `reset()` return the cached result without re-reading disk."
        "When a UTF-8 file has no BOM, `file()` and `source()` share the same backing buffer."
        "`dependencies()` yields only files accessed since the last `reset()`."
    ]
    errors = {
        FileNotFound = "The file does not exist under its `FsRoot`."
        PathEscapes = "`VirtualPath::realize` rejected a path escaping the project or package root."
        InvalidUtf8 = "The file bytes are not valid UTF-8 when requested as a `Source`."
        IsDirectory = "The target path is a directory."
    }
    satisfies = [ref.requirement("incremental_recompilation")]
    preserves = [ref.invariant("fs_root_path_containment"), ref.invariant("file_slot_bom_isolated")]
}

impl.Bind(ref.component("kit").operation("load_file")) {
    code = [
        impl.symbol("FileStore::source", file = "crates/typst-kit/src/files.rs", purpose = "Loads or reuses a cached `Source`.")
        impl.symbol("FileStore::file", file = "crates/typst-kit/src/files.rs", purpose = "Loads or reuses cached `Bytes`.")
        impl.symbol("FsRoot::load", file = "crates/typst-kit/src/files.rs", purpose = "Realizes a `VirtualPath` inside the root and reads its bytes.")
    ]
    verified_by = [
        impl.symbol("test_file_store_source_via_file", purpose = "Transitions `Loaded` -> `Parsed` when requested as bytes then source.")
        impl.symbol("test_file_store_bom", purpose = "Verifies UTF-8 BOM is retained in `file()` and stripped in `source()`.")
        impl.symbol("test_file_store_storage_reuse", purpose = "Asserts pointer equality when buffer storage is shared.")
        impl.symbol("test_file_store_cycles", purpose = "Checks `reset()` reloads changed files and updates `dependencies()`.")
    ]
}

ext.PhaseOp(ref.component("kit"), "obtain_package") {
    title = "Obtain package root"
    interface = ref.interface("package_registry")
    phase = "host"
    input_repr = "PackageSpec"
    output_repr = "FsRoot"
    world_access = "direct_host"
    failure_mode = "host_error"
    statement = "Resolves a `PackageSpec` in priority order: local data directory, then package cache directory, then downloading `{url}/preview/{name}-{version}.tar.gz` from Typst Universe into the cache."
    calls = [ref.component("kit").operation("store_package")]
    post = [
        "Non-`preview` namespaces are never requested from Typst Universe."
        "On HTTP 404, consults the lazily deserialized package index to report `VersionNotFound` with the latest available version when possible."
    ]
    errors = {
        NotFound = "The package does not exist locally or in the registry."
        VersionNotFound = "The package exists in the index, but the requested version does not."
        NetworkFailed = "Downloading the tarball failed."
        MalformedArchive = "Unpacking the gzip tarball failed."
    }
    satisfies = [ref.requirement("package_imports")]
    preserves = [ref.invariant("package_store_atomic")]
}

impl.Bind(ref.component("kit").operation("obtain_package")) {
    code = [
        impl.symbol("SystemPackages::obtain", file = "crates/typst-kit/src/packages.rs", purpose = "Checks data dir, then cache dir, then downloads and stores `preview` packages.")
        impl.symbol("UniversePackages::package", file = "crates/typst-kit/src/packages.rs", purpose = "Downloads and decompresses a `.tar.gz` archive from the registry.")
        impl.symbol("UniversePackages::latest_version", file = "crates/typst-kit/src/packages.rs", purpose = "Scans the lazily deserialized index for the highest matching version.")
    ]
    verified_by = [
        impl.symbol("lazy_deserialize_index", purpose = "Verifies malformed index entries are skipped instead of breaking lookups.")
        impl.symbol("test_package_resolved", purpose = "Resolves a local package from `--package-path`.")
        impl.symbol("test_package_unresolved", purpose = "Reports `package not found` for missing packages.")
    ]
}

ext.PhaseOp(ref.component("kit"), "store_package") {
    title = "Store package atomically"
    phase = "host"
    input_repr = "PackageSpec + archive writer"
    output_repr = "cached package directory"
    world_access = "direct_host"
    failure_mode = "host_error"
    statement = "Unpacks a downloaded package into a randomized sibling `.tmp-<version>-<rand>` directory on the same mount point, then atomically renames it into place, cleaning up the temp directory on drop."
    post = [
        "If another Typst process finishes moving the same version first (`DirectoryNotEmpty`), `store` succeeds and discards its temp directory."
        "Failed unpacks never leave a half-populated package directory at the final path."
    ]
    errors = {
        MalformedArchive = "The write/unpack callback failed; `Tempdir::drop` removes the partial temp directory."
        IoError = "Creating the temp directory or renaming it into place failed."
    }
    satisfies = [ref.requirement("package_imports")]
    preserves = [ref.invariant("package_store_atomic")]
}

impl.Bind(ref.component("kit").operation("store_package")) {
    code = [
        impl.symbol("FsPackages::store", file = "crates/typst-kit/src/packages.rs", purpose = "Creates a sibling `Tempdir`, unpacks into it, and calls `std::fs::rename`.")
        impl.symbol("Tempdir::create", file = "crates/typst-kit/src/packages.rs", purpose = "RAII temporary directory removed automatically on drop.")
    ]
}

ext.PhaseOp(ref.component("kit"), "watch_dependencies") {
    title = "Watch compilation dependencies"
    phase = "host"
    input_repr = "dependency PathBuf iterator"
    output_repr = "change notification"
    world_access = "direct_host"
    failure_mode = "host_error"
    statement = "Updates the watched path set via mark-and-sweep, ignores events on the output file, re-arms watches after editor remove/rename saves, polls missing files, and batches rapid event bursts."
    reads = [ref.component("kit").state("watcher_state")]
    writes = [ref.component("kit").state("watcher_state")]
    post = [
        "Events targeting the output file do not trigger a recompile loop."
        "Event batching returns within `STARVE_TIMEOUT` (500ms) even under continuous filesystem writes."
    ]
    errors = {
        WatchError = "The OS file watcher failed to watch a path or reported an event error."
    }
    satisfies = [ref.requirement("incremental_recompilation")]
}

impl.Bind(ref.component("kit").operation("watch_dependencies")) {
    code = [
        impl.symbol("Watcher::update", file = "crates/typst-kit/src/watcher.rs", purpose = "Mark-and-sweep updates watched paths and records missing paths.")
        impl.symbol("Watcher::wait", file = "crates/typst-kit/src/watcher.rs", purpose = "Waits for and batches relevant filesystem events or missing-file creation.")
    ]
}

ext.PhaseOp(ref.component("kit"), "serve_live_http") {
    title = "Serve live-reload HTTP preview"
    phase = "host"
    input_repr = "HTML string or Bundle + VirtualFs"
    output_repr = "HTTP responses + SSE reload events"
    world_access = "direct_host"
    failure_mode = "host_error"
    statement = "Binds localhost (specified port or 3000..=3005), injects the `/__events` EventSource reload script into HTML responses, and broadcasts SSE reload events whenever the router bucket updates."
    reads = [ref.component("kit").state("http_server_bucket")]
    writes = [ref.component("kit").state("http_server_bucket")]
    post = ["`set_html` and `set_bundle` swap the active router and wake all connected SSE listeners."]
    errors = {
        PortInUse = "The requested port is already bound or all fallback ports 3000..=3005 are occupied."
    }
    satisfies = [ref.requirement("export_html")]
}

impl.Bind(ref.component("kit").operation("serve_live_http")) {
    code = [
        impl.symbol("HttpServer::new", file = "crates/typst-kit/src/server.rs", purpose = "Starts the localhost HTTP server thread with placeholder HTML.")
        impl.symbol("HttpServer::set_html", file = "crates/typst-kit/src/server.rs", purpose = "Swaps the served HTML and triggers browser reload.")
        impl.symbol("HttpServer::set_bundle", file = "crates/typst-kit/src/server.rs", purpose = "Serves bundle files and `index.html` redirects with live reload.")
    ]
}

# ===================================================================
# Invariants & Decisions
# ===================================================================

ael.Invariant("package_store_atomic") {
    title = "Package cache writes are atomic"
    category = "consistency"
    statement = "`FsPackages::store` unpacks archives into a sibling temporary directory on the same filesystem and renames it into place, treating `DirectoryNotEmpty` as a benign concurrent win, so partial downloads never appear at the final package path."
    scope = [ref.component("kit")]
    assumes = [ref.assumption("package_cache_intact")]
}

ael.Invariant("fs_root_path_containment") {
    title = "Filesystem roots reject escaping paths"
    category = "security"
    statement = "`FsRoot::resolve` translates every virtual path through `VirtualPath::realize`, rejecting traversal outside the project or package root directory (note: symlinks inside the root are not blocked)."
    scope = [ref.component("kit")]
}

impl.Bind(ref.invariant("fs_root_path_containment")) {
    verified_by = [
        impl.symbol("test_path_project_root", purpose = "Checks root-relative resolution inside `--root`.")
        impl.symbol("test_path_to_package", purpose = "Checks project and package roots stay isolated from each other.")
        impl.symbol("test_template_path_escapes", purpose = "Checks `../` escaping a package root is rejected.")
    ]
}

ael.Invariant("file_slot_bom_isolated") {
    title = "UTF-8 BOM isolated between raw file and parsed source"
    category = "consistency"
    statement = "`FileSlot` shares a single backing buffer between `file()` and `source()` only when the file has no UTF-8 BOM; when a BOM is present, `file()` retains it while `source()` strips it."
    scope = [ref.component("kit")]
}

impl.Bind(ref.invariant("file_slot_bom_isolated")) {
    verified_by = [
        impl.symbol("test_file_store_bom", purpose = "Checks BOM is preserved for `file()` and stripped for `source()`.")
        impl.symbol("test_file_store_storage_reuse", purpose = "Checks pointer-identical storage sharing when there is no BOM.")
    ]
}

ael.Decision("kit_feature_gated_host_blocks") {
    title = "Zero-default Cargo features in typst-kit"
    statement = "`typst-kit` disables all optional host capabilities by default (`default = []`) so embedders select only the features they use."
    rationale = "Host capabilities pull heavy OS dependencies (`ureq`, `openssl`, `notify`, `tiny_http`, `fontdb`, `typst-assets`); opt-in features let lightweight tools reuse `FileStore` and `FontStore` without networking or embedded fonts."
    governs = [ref.component("kit")]
    motivated_by = [ref.requirement("package_imports")]
    rejected_alternatives = {
        all_features_default = "Enabling networking, watching, and embedded fonts by default would bloat every downstream Rust embedder."
    }
}
