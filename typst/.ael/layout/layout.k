# typst-layout: lays realized content out into frames and pages.

import ael
import ael.impl
import ael.ref
import ext

ael.Component("layout") {
    title = "Layout engine"
    parent = ref.component("compiler")
    runtime = "in_process_rust_crate"
    statement = "Lays realized content out into regions and frames: pages, flows, paragraphs, grids and tables, math, stacks, shapes, images, and transforms, producing a `PagedDocument`."
    description = "Layout is the most expensive phase, so results are memoized per element; the crate registers its native show rules through `Routines::rules`."
    implements = [ref.interface("routines_table")]
    consumes = [ref.interface("world_trait")]
    uses = [
        ref.component("layout_flow")
        ref.component("layout_pages")
        ref.component("layout_grid")
        ref.component("layout_math")
        ael.Use(ref.component("library")) { purpose = "Uses `Engine`, routines, and diagnostics." }
        ael.Use(ref.component("engine")) { purpose = "Checks layout nesting depth on `Route` and delays errors on `Engine`." }
        ael.Use(ref.component("foundations")) { purpose = "Reads content, packed elements, and style chains." }
        ael.Use(ref.component("layout_model")) { purpose = "Produces frames and reads regions, sizes, and layout elements." }
        ael.Use(ref.component("introspection")) { purpose = "Assigns locations and builds the paged introspector." }
        ael.Use(ref.component("model")) { purpose = "Lays out lists, enums, figures, and document metadata." }
        ael.Use(ref.component("visualize")) { purpose = "Lays out shapes, images, and paints." }
        ael.Use(ref.component("text")) { purpose = "Reads text styles for decorations and spacing." }
        ael.Use(ref.component("math_model")) { purpose = "Registers equation show rules." }
        ael.Use(ref.component("syntax")) { purpose = "Spans on frame items." }
        ael.Use(ref.component("utils")) { purpose = "Numeric and collection helpers." }
        ael.Use(ref.component("comemo")) { purpose = "Memoizes element, paragraph, and document layout." }
    ]
    forbids = [
        ael.Forbid(ref.component("eval")) { reason = "Layout re-enters user code only through show rules and `Func::call`, which go through the Routines table.", per = [ref.decision("routines_function_table")] }
        ael.Forbid(ref.component("realize")) { reason = "Layout realizes content through `Routines::realize`, keeping the crates independently compilable.", per = [ref.decision("routines_function_table")] }
        ael.Forbid(ref.component("typst")) { reason = "The facade wires layout into the Routines table; a reverse edge is a crate cycle." }
        ael.Forbid(ref.component("html")) { reason = "HTML export does not use frames-based layout; the paged and HTML paths stay separate.", per = [ref.decision("four_phase_pipeline")] }
        ael.Forbid(ref.component("pdf")) { reason = "Exporters consume `PagedDocument`; typst-pdf depends on typst-layout, so a reverse edge is a crate cycle." }
        ael.Forbid(ref.component("svg")) { reason = "typst-svg depends on typst-layout; a reverse edge is a crate cycle." }
        ael.Forbid(ref.component("render")) { reason = "typst-render depends on typst-layout; a reverse edge is a crate cycle." }
        ael.Forbid(ref.component("bundle")) { reason = "typst-bundle composes layout and exporters; a reverse edge is a crate cycle." }
    ]
    preserves = [ref.invariant("route_nesting_bounded"), ref.invariant("paged_document_thread_safe")]
}

impl.Bind(ref.component("layout")) {
    owns = [impl.glob("crates/typst-layout/**", purpose = "Layout crate root, native rules, document type, and element layouters; flow, inline, grid, math, and pages are owned by children.")]
    code = [
        impl.symbol("PagedDocument", purpose = "Laid-out pages, document info, and the paged introspector.")
        impl.symbol("register", file = "crates/typst-layout/src/rules.rs", purpose = "Registers native show rules for paged layout.")
    ]
}

ext.RoutineOp(ref.component("layout"), "register_rules") {
    title = "Register layout rules"
    interface = ref.interface("routines_table")
    routine = "rules"
    implemented_in = "typst-layout"
    called_from = ["typst-library"]
    statement = "Adds the paged-target native show rules (how each built-in element lays out) to the rule map that `LibraryBuilder::build` collects."
    pre = ["Called once while building a `Library`, together with `typst_html::register`."]
    post = ["Every built-in element that has paged layout has a native rule for the paged target."]
}

impl.Bind(ref.component("layout").operation("register_rules")) {
    code = [impl.symbol("register", file = "crates/typst-layout/src/rules.rs", purpose = "Native rule registration for the paged target.")]
}

ael.Invariant("paged_document_thread_safe") {
    title = "PagedDocument is Send and Sync"
    category = "safety"
    statement = "`PagedDocument` is `Send + Sync`, so hosts can export pages in parallel and share documents across threads."
    scope = [ref.component("layout")]
}

impl.Bind(ref.invariant("paged_document_thread_safe")) {
    verified_by = [impl.symbol("test_paged_document_is_send_and_sync", purpose = "Compile-time assertion that `PagedDocument: Send + Sync`.")]
}

# ===================================================================
# pages
# ===================================================================

ael.Component("layout_pages") {
    title = "Page layout"
    parent = ref.component("layout")
    runtime = "in_process_rust_crate"
    statement = "Root-level document layout: realizes the document, collects page runs, lays out each run with its page styles, and finalizes numbering, headers, footers, and tags."
    uses = [
        ref.component("layout")
        ref.component("layout_flow")
        ael.Use(ref.component("library")) { purpose = "Uses routines and World." }
        ael.Use(ref.component("engine")) { purpose = "Uses `Engine` and diagnostics during page layout." }
        ael.Use(ref.component("foundations")) { purpose = "Reads page styles from style chains." }
        ael.Use(ref.component("layout_model")) { purpose = "Uses `PageElem`, frames, and regions." }
        ael.Use(ref.component("introspection")) { purpose = "Maintains the manual page counter and locators." }
        ael.Use(ref.component("model")) { purpose = "Collects document info from `set document`." }
        ael.Use(ref.component("text")) { purpose = "Reads text direction for page bindings." }
        ael.Use(ref.component("visualize")) { purpose = "Paints page fills." }
        ael.Use(ref.component("syntax")) { purpose = "Spans for page diagnostics." }
        ael.Use(ref.component("utils")) { purpose = "`LazyHash` and `Protected`." }
        ael.Use(ref.component("comemo")) { purpose = "Memoizes document and page-run layout." }
    ]
}

impl.Bind(ref.component("layout_pages")) {
    owns = [impl.glob("crates/typst-layout/src/pages/**", purpose = "Document-level page collection, page-run layout, and finalization.")]
    code = [impl.symbol("layout_document", purpose = "Public entry for paged document layout.")]
}

ext.PhaseOp(ref.component("layout_pages"), "layout_document") {
    title = "Layout document"
    phase = "layout"
    input_repr = "Content"
    output_repr = "PagedDocument"
    memoized = True
    tracked_inputs = ["world", "library", "introspector", "traced", "sink", "route"]
    world_access = "tracked_world"
    failure_mode = "source_diagnostics"
    statement = "Performs root-level realization, then lays out page runs (in parallel where possible) and finalizes pages into a `PagedDocument`, against the introspector of the previous pass."
    calls = [ref.component("layout_flow").operation("layout_frame")]
    pre = ["Called by `PagedDocument::create` inside the introspection loop with that pass's engine."]
    post = [
        "Page sizes and regions come from the page configuration in the content's style chain, not from a caller-provided region."
        "The document's introspector indexes every located element for the next pass."
    ]
    errors = {
        LayoutError = "Errors from element layout are returned or delayed for the introspection loop."
    }
    satisfies = [ref.requirement("typeset_paged_documents")]
}

impl.Bind(ref.component("layout_pages").operation("layout_document")) {
    code = [impl.symbol("layout_document", purpose = "Calls the memoized `layout_document_impl` with the engine's tracked parts.")]
    verified_by = [
        impl.file("tests/suite/layout/page.typ", purpose = "Page sizes, margins, headers, footers, and numbering.")
        impl.file("tests/suite/layout/pagebreak.typ", purpose = "Page breaks and page-run boundaries.")
    ]
}

# ===================================================================
# flow
# ===================================================================

ael.Component("layout_flow") {
    title = "Flow layout"
    parent = ref.component("layout")
    runtime = "in_process_rust_crate"
    statement = "Block-level flow layout across regions: collection, distribution, composition of floats, footnotes, and columns, and the `layout_frame`/`layout_fragment` entry points."
    uses = [
        ref.component("layout")
        ref.component("layout_inline")
        ael.Use(ref.component("library")) { purpose = "Uses `Engine`, routines, and diagnostics." }
        ael.Use(ref.component("engine")) { purpose = "Checks layout nesting depth on `Route` and delays errors on `Engine`." }
        ael.Use(ref.component("foundations")) { purpose = "Reads content and style chains." }
        ael.Use(ref.component("layout_model")) { purpose = "Produces frames and fragments over regions." }
        ael.Use(ref.component("introspection")) { purpose = "Locates footnotes and placed elements." }
        ael.Use(ref.component("model")) { purpose = "Lays out footnotes and paragraphs." }
        ael.Use(ref.component("text")) { purpose = "Reads line heights and leading." }
        ael.Use(ref.component("visualize")) { purpose = "Paints block fills and strokes." }
        ael.Use(ref.component("syntax")) { purpose = "Spans for flow diagnostics." }
        ael.Use(ref.component("utils")) { purpose = "Numeric helpers." }
        ael.Use(ref.component("comemo")) { purpose = "Memoizes fragment layout and block collection." }
    ]
    preserves = [ref.invariant("route_nesting_bounded")]
}

impl.Bind(ref.component("layout_flow")) {
    owns = [impl.glob("crates/typst-layout/src/flow/**", purpose = "Flow collection, distribution, composition, and block layout.")]
    code = [impl.symbol("layout_frame", purpose = "Lays content out into a single region, producing one frame.")]
}

ext.RoutineOp(ref.component("layout_flow"), "layout_frame") {
    title = "Layout frame"
    interface = ref.interface("routines_table")
    routine = "layout_frame"
    implemented_in = "typst-layout"
    called_from = ["typst-library", "typst-html"]
    statement = "Lays content out into exactly one region and returns one frame; used by `measure`, `layout`, tilings, and HTML frames."
    calls = [ref.component("engine").operation("check_nesting")]
    pre = ["The caller provides a locator and a single region."]
    post = [
        "Returns exactly one frame even when the content would break across regions."
        "Nesting deeper than 72 layout levels is an error."
    ]
    errors = {
        MaxLayoutDepth = "`maximum layout depth exceeded`."
    }
    preserves = [ref.invariant("route_nesting_bounded")]
}

impl.Bind(ref.component("layout_flow").operation("layout_frame")) {
    code = [impl.symbol("layout_frame", purpose = "Single-region wrapper around fragment layout.")]
    verified_by = [impl.file("tests/suite/layout/measure.typ", purpose = "`measure` lays content out into a single frame through the routine.")]
}

# ===================================================================
# inline, grid, math (internal to the layout crate)
# ===================================================================

ael.Component("layout_inline") {
    title = "Inline layout"
    parent = ref.component("layout")
    visibility = "internal"
    runtime = "in_process_rust_crate"
    statement = "Paragraph layout: collection, bidi, shaping with rustybuzz, hyphenation, Knuth-Plass and simple line breaking, justification, and line finalization."
    uses = [
        ref.component("layout")
        ref.component("layout_flow")
        ael.Use(ref.component("library")) { purpose = "Uses World fonts." }
        ael.Use(ref.component("engine")) { purpose = "Uses `Engine` and diagnostics." }
        ael.Use(ref.component("foundations")) { purpose = "Reads content and style chains." }
        ael.Use(ref.component("layout_model")) { purpose = "Produces line frames." }
        ael.Use(ref.component("text")) { purpose = "Shapes text with fonts, languages, and features." }
        ael.Use(ref.component("introspection")) { purpose = "Locates inline elements." }
        ael.Use(ref.component("model")) { purpose = "Reads paragraph settings." }
        ael.Use(ref.component("visualize")) { purpose = "Paints text decorations." }
        ael.Use(ref.component("syntax")) { purpose = "Spans on glyphs for jump-to-source." }
        ael.Use(ref.component("utils")) { purpose = "Numeric helpers." }
        ael.Use(ref.component("comemo")) { purpose = "Memoizes paragraph layout and shaping." }
    ]
}

impl.Bind(ref.component("layout_inline")) {
    owns = [impl.glob("crates/typst-layout/src/inline/**", purpose = "Paragraph and inline layout.")]
    code = [impl.symbol("layout_par", purpose = "Lays out a paragraph into lines.")]
}

ext.PhaseOp(ref.component("layout_inline"), "layout_par") {
    title = "Layout paragraph"
    phase = "layout"
    input_repr = "Packed<ParElem>"
    output_repr = "Fragment"
    memoized = True
    tracked_inputs = ["world", "introspector", "traced", "sink", "route", "locator"]
    world_access = "tracked_world"
    failure_mode = "source_diagnostics"
    statement = "Prepares, shapes, breaks, and justifies a paragraph into one frame per line, memoized per paragraph."
    post = [
        "Line breaks are optimal (Knuth-Plass) or greedy depending on `linebreaks`, with hyphenation by language."
        "Each glyph carries its source span for jump-to-source."
    ]
}

impl.Bind(ref.component("layout_inline").operation("layout_par")) {
    code = [impl.symbol("layout_par", purpose = "Paragraph layout entry point.")]
    verified_by = [
        impl.file("tests/suite/layout/inline/linebreak.typ", purpose = "Line breaking behavior.")
        impl.file("tests/suite/layout/inline/justify.typ", purpose = "Justification behavior.")
    ]
}

ael.Component("layout_grid") {
    title = "Grid layout"
    parent = ref.component("layout")
    visibility = "internal"
    runtime = "in_process_rust_crate"
    statement = "Grid and table layout: track sizing, rowspans and colspans, repeated headers and footers across regions, and cell strokes."
    uses = [
        ref.component("layout_flow")
        ael.Use(ref.component("library")) { purpose = "Uses library definitions." }
        ael.Use(ref.component("engine")) { purpose = "Uses `Engine` and diagnostics during grid layout." }
        ael.Use(ref.component("foundations")) { purpose = "Reads content and style chains." }
        ael.Use(ref.component("layout_model")) { purpose = "Uses resolved grid cells and regions." }
        ael.Use(ref.component("introspection")) { purpose = "Locates cells." }
        ael.Use(ref.component("model")) { purpose = "Lays out table elements." }
        ael.Use(ref.component("text")) { purpose = "Reads text direction for RTL grids." }
        ael.Use(ref.component("visualize")) { purpose = "Paints cell fills and strokes." }
        ael.Use(ref.component("syntax")) { purpose = "Spans for grid diagnostics." }
        ael.Use(ref.component("utils")) { purpose = "Numeric helpers." }
    ]
}

impl.Bind(ref.component("layout_grid")) {
    owns = [impl.glob("crates/typst-layout/src/grid/**", purpose = "Grid layouter, lines, rowspans, and repeated headers and footers.")]
    code = [impl.symbol("layout_grid", purpose = "Lays out a grid element across regions.")]
}

ext.PhaseOp(ref.component("layout_grid"), "layout_grid") {
    title = "Layout grid"
    phase = "layout"
    input_repr = "Packed<GridElem>"
    output_repr = "Fragment"
    world_access = "tracked_world"
    failure_mode = "source_diagnostics"
    statement = "Sizes tracks, places cells, and lays out rows across regions, repeating headers and footers and splitting rowspans."
    post = ["Headers and footers repeat on every region they are configured to repeat in; orphaned headers move to the next region."]
}

impl.Bind(ref.component("layout_grid").operation("layout_grid")) {
    code = [impl.symbol("layout_grid", purpose = "Grid layout entry point.")]
    verified_by = [
        impl.file("tests/suite/layout/grid/headers.typ", purpose = "Repeated and orphaned headers.")
        impl.file("tests/suite/layout/grid/rowspan.typ", purpose = "Rowspans across regions.")
    ]
}

ael.Component("layout_math") {
    title = "Math layout"
    parent = ref.component("layout")
    visibility = "internal"
    runtime = "in_process_rust_crate"
    statement = "Math layout using OpenType MATH tables: fractions, scripts, radicals, delimiters, accents, matrices, and multi-line alignment."
    uses = [
        ref.component("layout")
        ref.component("layout_inline")
        ref.component("layout_flow")
        ael.Use(ref.component("library")) { purpose = "Uses World fonts." }
        ael.Use(ref.component("engine")) { purpose = "Uses `Engine` and diagnostics." }
        ael.Use(ref.component("foundations")) { purpose = "Reads content and style chains." }
        ael.Use(ref.component("layout_model")) { purpose = "Produces frames." }
        ael.Use(ref.component("math_model")) { purpose = "Lays out math IR items resolved from equations." }
        ael.Use(ref.component("text")) { purpose = "Shapes math glyphs with font MATH constants." }
        ael.Use(ref.component("visualize")) { purpose = "Paints fraction lines and cancel strokes." }
        ael.Use(ref.component("introspection")) { purpose = "Locates equations." }
        ael.Use(ref.component("model")) { purpose = "Numbers block equations." }
        ael.Use(ref.component("syntax")) { purpose = "Spans on math glyphs." }
        ael.Use(ref.component("utils")) { purpose = "Numeric helpers." }
        ael.Use(ref.component("comemo")) { purpose = "Memoizes glyph assembly." }
    ]
}

impl.Bind(ref.component("layout_math")) {
    owns = [impl.glob("crates/typst-layout/src/math/**", purpose = "Math layout from math IR.")]
    code = [
        impl.symbol("layout_equation_block", purpose = "Lays out a block equation with numbering.")
        impl.symbol("layout_equation_inline", purpose = "Lays out an inline equation into line items.")
    ]
}
