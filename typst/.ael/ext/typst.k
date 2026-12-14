"""Typst-specific AEL vocabulary: compiler phase operations, comemo memoization, the Routines dynamic-linking table, exporters, bounded recursion guards, and feature flags."""
import ael

# Inputs that comemo tracks for a memoized compiler function. A memoized
# function may observe the environment only through these.
type TrackedInput = "world" | "introspector" | "context" | "sink" | "route" | "traced" | "locator" | "library"

schema PhaseOp[comp: ael.ComponentRef, slug: str](ael.Operation):
    """An operation at one stage of the parse -> eval -> realize -> layout -> export pipeline, with its comemo memoization and failure contract."""
    id = "${comp.id}::${slug}" if (comp and len(slug) > 0) else ""
    component: ael.ComponentRef = comp
    subtype: str = "phase_op"
    # The compiler stage this operation belongs to. `host` is environment-side code (CLI, kit) outside the pure compiler.
    phase: "parse" | "eval" | "realize" | "layout" | "introspect" | "export" | "ide" | "host"
    # The representation this operation consumes (e.g. "&str", "Source", "Content", "Pair list", "PagedDocument").
    input_repr: str
    # The representation this operation produces (e.g. "SyntaxNode", "Module", "Frame", "PagedDocument", "bytes").
    output_repr: str
    # True when the operation (or its internal implementation) is a `#[comemo::memoize]` function.
    memoized: bool = False
    # The comemo-tracked inputs that key the memoized result.
    tracked_inputs?: [TrackedInput]
    # How the environment (files, fonts, today) is reached: never, only through the tracked `World`, or directly from the host OS.
    world_access: "none" | "tracked_world" | "direct_host" = "none"
    # How failures surface to the caller.
    failure_mode: "error_nodes" | "source_diagnostics" | "delayed_until_final_iteration" | "export_diagnostics" | "host_error" | "infallible"

    check:
        len(tracked_inputs or []) > 0 if memoized, "memoized PhaseOps must name the comemo-tracked inputs that key their cache"
        world_access != "direct_host" if memoized, "memoized PhaseOps must reach files, fonts, and time only through the tracked World"
        world_access != "direct_host" if phase != "host", "only host-phase operations may touch the host OS directly; compiler phases go through World"
        failure_mode == "error_nodes" if phase == "parse", "parsing never fails: syntax errors are embedded as error nodes"
        input_repr in ["PagedDocument", "Page", "Frame", "HtmlDocument", "Bundle"] if phase == "export", "export operations must consume a layouted document, page, HTML document, or bundle"
        len(post or []) > 0, "PhaseOps must declare observable postconditions"

schema RoutineOp[comp: ael.ComponentRef, slug: str](ael.Operation):
    """An implementation registered in the `Routines` function-pointer table so lower crates can call up into higher crates without a crate cycle."""
    id = "${comp.id}::${slug}" if (comp and len(slug) > 0) else ""
    component: ael.ComponentRef = comp
    subtype: str = "routine"
    # The field name in `typst_library::routines::Routines`.
    routine: "rules" | "eval_string" | "eval_closure" | "realize" | "layout_frame" | "html_mathml_body" | "html_span_filled"
    # The crate whose function fills the table slot in `typst::ROUTINES`.
    implemented_in: "typst-eval" | "typst-realize" | "typst-layout" | "typst-html"
    # Crates that reach this implementation only through the table, never by import.
    called_from: [str]

    check:
        interface != None, "RoutineOps must name the routines_table interface they are reached through"
        len(called_from) > 0, "RoutineOps must name the lower crates that call through the table"
        implemented_in not in called_from, "a routine is reached through the table only from crates other than its implementing crate"
        len(pre or []) > 0, "RoutineOps must state the caller-side preconditions of the function pointer"

schema ExportOp[comp: ael.ComponentRef, slug: str](ael.Operation):
    """An exporter that turns a layouted document (or HTML document) into output bytes."""
    id = "${comp.id}::${slug}" if (comp and len(slug) > 0) else ""
    component: ael.ComponentRef = comp
    subtype: str = "export_op"
    # The output format.
    format: "pdf" | "svg" | "png" | "html" | "bundle"
    # The document representation the exporter consumes.
    consumes: "PagedDocument" | "Page" | "HtmlDocument" | "Bundle"
    # True when the exporter validates output against external conformance standards (PDF/A, PDF/UA).
    validates_standards: bool = False
    # Standards families checked when validates_standards is set.
    standards?: [str]

    check:
        consumes in ["HtmlDocument", "Bundle"] if format == "html", "the HTML exporter consumes an HtmlDocument, never frames"
        consumes in ["PagedDocument", "Page"] if format in ["pdf", "svg", "png"], "paged exporters consume a PagedDocument or a Page"
        len(standards or []) > 0 if validates_standards, "standards-validating exporters must list their standards"
        len(errors or {}) > 0 if validates_standards, "standards-validating exporters must document validation failures in errors"
        len(post or []) > 0, "ExportOps must declare observable postconditions"

schema BoundedRecursion[slug: str](ael.Invariant):
    """A hard bound on nesting or iteration that turns runaway user input into a diagnostic instead of a stack overflow or an endless loop."""
    id = slug
    subtype: str = "bounded_recursion"
    # The numeric limit enforced in code.
    limit: int
    # The source constant that holds the limit.
    limit_symbol: str
    # What the user observes when the bound is hit.
    on_exceed: "error" | "warning" | "error_node"
    # The diagnostic message the user sees.
    message: str

    check:
        limit > 0, "BoundedRecursion limit must be positive"
        len(limit_symbol) > 0, "BoundedRecursion must name the constant that holds its limit"
        len(message) > 0, "BoundedRecursion must quote the diagnostic users see"

schema LanguageFeature[comp: ael.ComponentRef, slug: str](ael.Config):
    """An in-development Typst feature (`typst_library::Feature`) that a host enables at library construction, e.g. via `--features`."""
    id = "${comp.id}::${slug}" if (comp and len(slug) > 0) else ""
    component: ael.ComponentRef = comp
    subtype: str = "language_feature"
    # The `Feature` display name accepted by `--features` / `TYPST_FEATURES`.
    feature: "html" | "bundle" | "a11y-extras"
    # True when compiling a target that needs this feature errors instead of warning while the feature is off.
    gates_target: bool = False

    check:
        set_at == "boot", "LanguageFeatures are fixed when the Library is built"
        values == ["off", "on"], "LanguageFeature must declare values = [\"off\", \"on\"]"
        default == "off", "in-development features are off unless a host opts in"

schema CargoFeature[comp: ael.ComponentRef, slug: str](ael.Config):
    """A compile-time Cargo feature that pulls optional host functionality into a crate."""
    id = "${comp.id}::${slug}" if (comp and len(slug) > 0) else ""
    component: ael.ComponentRef = comp
    subtype: str = "cargo_feature"
    # The exact Cargo feature name.
    cargo_feature: str
    # Other features or optional dependencies this feature enables.
    enables?: [str]
    # True when the feature is in the crate's `default` feature set.
    in_default_set: bool = False

    check:
        set_at == "compile", "CargoFeature must declare set_at = \"compile\""
        values == ["off", "on"], "CargoFeature must declare values = [\"off\", \"on\"]"
        default == ("on" if in_default_set else "off"), "CargoFeature default must match in_default_set"
        len(cargo_feature) > 0, "CargoFeature must name its Cargo feature"
