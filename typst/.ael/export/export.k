# Exporters: HTML, PDF (with accessibility tagging), SVG, PNG rendering, and multi-file bundles.

import ael
import ael.impl
import ael.ref
import ext

# ===================================================================
# html
# ===================================================================

ael.Component("html") {
    title = "HTML exporter"
    parent = ref.component("exporters")
    runtime = "in_process_rust_crate"
    statement = "Builds an `HtmlDocument` from realized content (HTML elements, typed attributes, CSS, MathML) and encodes it as HTML text; registers HTML show rules."
    description = "Unlike paged exporters, HTML export starts from content instead of frames; embedded frames are rendered as inline SVG."
    implements = [ref.interface("routines_table")]
    uses = [
        ael.Use(ref.component("library")) { purpose = "Uses `Engine`, routines, formats, and diagnostics." }
        ael.Use(ref.component("engine")) { purpose = "Checks HTML nesting depth on `Route` and records diagnostics in `Sink`." }
        ael.Use(ref.component("foundations")) { purpose = "Reads content, elements, and style chains." }
        ael.Use(ref.component("introspection")) { purpose = "Builds the HTML introspector and link anchors." }
        ael.Use(ref.component("layout_model")) { purpose = "Lays out embedded frames through `Routines::layout_frame`." }
        ael.Use(ref.component("model")) { purpose = "Converts semantic elements into HTML tags." }
        ael.Use(ref.component("text")) { purpose = "Converts text and raw elements." }
        ael.Use(ref.component("math_model")) { purpose = "Converts equations to MathML." }
        ael.Use(ref.component("visualize")) { purpose = "Converts colors and paints to CSS." }
        ael.Use(ref.component("svg")) { purpose = "Renders embedded frames as inline SVG." }
        ael.Use(ref.component("syntax")) { purpose = "Spans for HTML diagnostics." }
        ael.Use(ref.component("utils")) { purpose = "Small helpers." }
        ael.Use(ref.component("macros")) { purpose = "Defines HTML elements and typed attributes." }
        ael.Use(ref.component("comemo")) { purpose = "Memoizes HTML document and fragment conversion." }
    ]
    forbids = [ael.Forbid(ref.component("bundle")) { reason = "typst-bundle composes the HTML exporter; a reverse edge is a crate cycle." }]
    satisfies = [ref.requirement("export_html")]
    preserves = [ref.invariant("route_nesting_bounded")]
}

impl.Bind(ref.component("html")) {
    owns = [impl.glob("crates/typst-html/**", purpose = "HTML DOM, conversion, CSS, MathML, encoding, and HTML show rules.")]
    code = [impl.symbol("html_document", purpose = "Builds an `HtmlDocument` from content.")]
}

ext.PhaseOp(ref.component("html"), "html_document") {
    title = "Build HTML document"
    phase = "layout"
    input_repr = "Content"
    output_repr = "HtmlDocument"
    memoized = True
    tracked_inputs = ["world", "library", "introspector", "traced", "sink", "route"]
    world_access = "tracked_world"
    failure_mode = "source_diagnostics"
    statement = "Realizes content for the HTML target and converts it into an HTML element tree with an introspector, inside the introspection loop."
    calls = [ref.component("engine").operation("check_nesting")]
    when = [ael.ConfigGate { config = ref.component("library").config("feature_html"), any_of = ["on"] }]
    post = [
        "Nesting deeper than 72 HTML levels is an error."
        "Link targets get anchors so references resolve within the document."
    ]
    errors = {
        MaxHtmlDepth = "`maximum HTML depth exceeded`."
        UnsupportedElement = "Elements without HTML support warn and are skipped."
    }
    satisfies = [ref.requirement("export_html")]
}

impl.Bind(ref.component("html").operation("html_document")) {
    code = [impl.symbol("html_document", purpose = "Entry point for HTML document conversion.")]
    verified_by = [impl.file("tests/suite/html/elem.typ", purpose = "HTML element construction, attributes, and nesting.")]
}

ext.ExportOp(ref.component("html"), "encode_html") {
    title = "Encode HTML"
    format = "html"
    consumes = "HtmlDocument"
    statement = "Serializes an `HtmlDocument` to HTML text, escaping text and attribute values and optionally pretty-printing."
    when = [ael.ConfigGate { config = ref.component("library").config("feature_html"), any_of = ["on"] }]
    post = ["Raw text elements (`script`, `style`) are checked so their content cannot terminate the element."]
    errors = {
        InvalidRawText = "Content of a raw text element would close it early."
    }
}

impl.Bind(ref.component("html").operation("encode_html")) {
    code = [impl.symbol("html", file = "crates/typst-html/src/encode.rs", purpose = "Encodes an HTML document into a string.")]
    verified_by = [impl.file("tests/suite/html/syntax.typ", purpose = "HTML serialization and escaping.")]
}

ext.RoutineOp(ref.component("html"), "html_mathml_body") {
    title = "MathML body routine"
    interface = ref.interface("routines_table")
    routine = "html_mathml_body"
    implemented_in = "typst-html"
    called_from = ["typst-library"]
    statement = "Returns the body of a MathML `HtmlElem` so library math code can treat it as an equation body."
    pre = ["The content's style chain is the one in effect where the element appears."]
    post = ["Returns `None` when the content is not a MathML element."]
}

impl.Bind(ref.component("html").operation("html_mathml_body")) {
    code = [impl.symbol("html_mathml_body", purpose = "Routine implementation registered in `typst::ROUTINES`.")]
    verified_by = [impl.file("tests/suite/html/mathml.typ", purpose = "MathML output for equations.")]
}

ext.RoutineOp(ref.component("html"), "html_span_filled") {
    title = "HTML filled span routine"
    interface = ref.interface("routines_table")
    routine = "html_span_filled"
    implemented_in = "typst-html"
    called_from = ["typst-library"]
    statement = "Wraps highlighted raw-block content in an HTML `<span>` with an inline CSS `color` property for `RawElem::synthesize`."
    pre = ["Called by `RawElem::synthesize` on the HTML target while `TextElem::fill` lacks direct HTML support."]
    post = ["Preserves the wrapped content's source span on the packed `HtmlElem`."]
}

impl.Bind(ref.component("html").operation("html_span_filled")) {
    code = [impl.symbol("html_span_filled", file = "crates/typst-html/src/rules.rs", purpose = "Routine implementation registered in `typst::ROUTINES`.")]
    verified_by = [impl.file("tests/suite/text/raw.typ", purpose = "`raw-html` and `raw-html-inline-spaces` test syntax-highlighted raw blocks in HTML output.")]
}

# ===================================================================
# pdf
# ===================================================================

ael.Component("pdf") {
    title = "PDF exporter"
    parent = ref.component("exporters")
    runtime = "in_process_rust_crate"
    statement = "Converts a `PagedDocument` into PDF bytes through krilla: pages, text and fonts, images, paints, links, outline, attachments, forms, metadata, and standards validation."
    implements = [ref.interface("pdf_output")]
    uses = [
        ref.component("pdf_tags")
        ael.Use(ref.component("layout")) { purpose = "Consumes `PagedDocument` and pages." }
        ael.Use(ref.component("library")) { purpose = "Uses formats and document info." }
        ael.Use(ref.component("engine")) { purpose = "Emits export diagnostics and warnings." }
        ael.Use(ref.component("foundations")) { purpose = "Reads smart options and labels." }
        ael.Use(ref.component("layout_model")) { purpose = "Walks frames and frame items." }
        ael.Use(ref.component("model")) { purpose = "Resolves links, outline entries, and document metadata." }
        ael.Use(ref.component("visualize")) { purpose = "Converts paints, gradients, tilings, and images." }
        ael.Use(ref.component("text")) { purpose = "Embeds fonts and glyph runs." }
        ael.Use(ref.component("introspection")) { purpose = "Resolves locations for links and named destinations." }
        ael.Use(ref.component("syntax")) { purpose = "Spans for export diagnostics." }
        ael.Use(ref.component("utils")) { purpose = "Hashing and numeric helpers." }
        ael.Use(ref.component("macros")) { purpose = "Defines PDF-specific elements such as attachments." }
        ael.Use(ref.component("krilla")) { purpose = "Writes and validates the PDF file." }
        ael.Use(ref.component("comemo")) { purpose = "Memoizes image and font conversion." }
    ]
    forbids = [ael.Forbid(ref.component("bundle")) { reason = "typst-bundle composes the PDF exporter; a reverse edge is a crate cycle." }]
    satisfies = [ref.requirement("typeset_paged_documents"), ref.requirement("accessible_pdf")]
    preserves = [ref.invariant("tagged_pdf_excludes_page_ranges"), ref.invariant("pdf_standards_enforced")]
}

impl.Bind(ref.component("pdf")) {
    owns = [impl.glob("crates/typst-pdf/**", purpose = "PDF conversion through krilla; tagging is owned by `pdf_tags`.")]
    code = [impl.symbol("PdfOptions", purpose = "Identifier, creator, timestamp, and format options (pages, tagged, standards).")]
}

ext.ExportOp(ref.component("pdf"), "export_pdf") {
    title = "Export PDF"
    interface = ref.interface("pdf_output")
    format = "pdf"
    consumes = "PagedDocument"
    validates_standards = True
    standards = ["PDF/A-1b", "PDF/A-2", "PDF/A-3", "PDF/A-4", "PDF/UA-1"]
    statement = "Resolves PDF options against the document's settings, converts pages, and serializes the PDF, failing with diagnostics if a requested standard or version cannot be met."
    calls = [ref.component("pdf_tags").operation("build_tag_tree")]
    pre = ["`ident`, when given, is stable across compilations of the same document; otherwise pass `Smart::Auto`."]
    post = [
        "Returns the PDF bytes and any export warnings."
        "The document identifier is a hash of `ident`, or of title and author when `ident` is auto; the ident itself is not leaked."
        "Tagging is on by default unless a page range is exported."
    ]
    errors = {
        TaggedWithPageRange = "Explicitly enabling tagging together with a page range is an error; with tagging on auto, a warning disables it."
        ValidationError = "krilla validators report a standard violation (missing alt text, tofu glyphs, transparency in PDF/A-1b) mapped back to source spans."
        IncompatibleStandards = "The requested standards or PDF version cannot be combined."
    }
    satisfies = [ref.requirement("accessible_pdf")]
    preserves = [ref.invariant("tagged_pdf_excludes_page_ranges"), ref.invariant("pdf_standards_enforced")]
}

impl.Bind(ref.component("pdf").operation("export_pdf")) {
    code = [
        impl.symbol("pdf", purpose = "Public entry returning `Warned<SourceResult<Vec<u8>>>`.")
        impl.symbol("PdfOptions::resolve", file = "crates/typst-pdf/src/lib.rs", purpose = "Merges host and document options and rejects tagged export with a page range.")
        impl.symbol("convert", file = "crates/typst-pdf/src/convert.rs", purpose = "Converts pages through krilla and maps validation errors to diagnostics.")
    ]
    verified_by = [
        impl.symbol("test_compile_pdf_tagged_and_pages", purpose = "CLI smoke test: tagged export with a page range fails.")
        impl.file("tests/suite/pdf/validation.typ", purpose = "Standards combinations, version conflicts, missing features, tofu, and page-range-with-tagged errors.")
    ]
}

ael.Invariant("tagged_pdf_excludes_page_ranges") {
    title = "Tagged PDF excludes page ranges"
    category = "safety"
    statement = "PDF export never produces a tagged PDF from a page subset: explicit tagging plus a page range is an error, and automatic tagging is turned off with a warning."
    description = "A structure tree for a subset of pages would reference content that is not in the file."
    scope = [ref.component("pdf")]
}

impl.Bind(ref.invariant("tagged_pdf_excludes_page_ranges")) {
    verified_by = [
        impl.symbol("test_compile_pdf_tagged_and_pages", purpose = "Asserts the CLI fails for `--pages` with forced tagging.")
        impl.symbol("test_compile_pages_warning_untagged", purpose = "Asserts the CLI warns that the page subset is exported untagged.")
    ]
}

ael.Invariant("pdf_standards_enforced") {
    title = "PDF standards enforced"
    category = "safety"
    statement = "When a PDF/A or PDF/UA standard is requested, export fails with source-mapped diagnostics instead of writing a file that claims conformance it does not have."
    scope = [ref.component("pdf"), ref.component("pdf_tags")]
}

impl.Bind(ref.invariant("pdf_standards_enforced")) {
    verified_by = [
        impl.file("tests/suite/pdf/validation.typ", purpose = "Validation failures for standards, versions, and missing features.")
        impl.symbol("test_compile_pdf_untagged_and_accessible_standard", purpose = "CLI rejects an accessible standard with tagging disabled.")
    ]
}

ael.Component("pdf_tags") {
    title = "PDF tagging"
    parent = ref.component("pdf")
    visibility = "internal"
    runtime = "in_process_rust_crate"
    statement = "Builds the PDF logical structure tree from introspection tags during page conversion: groups, tables, lists, figures, artifacts, languages, and alt text."
    uses = [
        ref.component("pdf")
        ael.Use(ref.component("layout")) { purpose = "Reads `PagedDocument` tags and pages." }
        ael.Use(ref.component("library")) { purpose = "Uses library definitions." }
        ael.Use(ref.component("engine")) { purpose = "Emits tagging diagnostics." }
        ael.Use(ref.component("foundations")) { purpose = "Reads content and packed elements behind tags." }
        ael.Use(ref.component("layout_model")) { purpose = "Walks frames and grid cells." }
        ael.Use(ref.component("model")) { purpose = "Maps headings, lists, tables, figures, and links to structure elements." }
        ael.Use(ref.component("text")) { purpose = "Propagates languages and text attributes." }
        ael.Use(ref.component("visualize")) { purpose = "Reads paints for text decoration attributes." }
        ael.Use(ref.component("introspection")) { purpose = "Consumes start and end tags with locations." }
        ael.Use(ref.component("math_model")) { purpose = "Tags equations." }
        ael.Use(ref.component("syntax")) { purpose = "Spans for tagging diagnostics." }
        ael.Use(ref.component("utils")) { purpose = "Small helpers." }
        ael.Use(ref.component("krilla")) { purpose = "Builds krilla tag trees and annotations." }
    ]
    preserves = [ref.invariant("pdf_standards_enforced")]
}

impl.Bind(ref.component("pdf_tags")) {
    owns = [impl.glob("crates/typst-pdf/src/tags/**", purpose = "Tag tree construction and resolution.")]
    code = [impl.symbol("resolve", file = "crates/typst-pdf/src/tags/resolve/mod.rs", purpose = "Resolves the accumulated tag tree into krilla structure and the document locale.")]
}

ael.Operation(ref.component("pdf_tags"), "build_tag_tree") {
    title = "Build tag tree"
    statement = "Steps through start and end tags while pages convert, then resolves the tree into PDF structure elements, validating children and grouping."
    post = ["Returns the krilla tag tree and the document's dominant locale."]
    errors = {
        InvalidStructure = "Structure that the targeted standard forbids (for example invalid table headers under PDF/UA) is reported with a hint."
    }
    preserves = [ref.invariant("pdf_standards_enforced")]
}

impl.Bind(ref.component("pdf_tags").operation("build_tag_tree")) {
    code = [
        impl.symbol("handle_start", file = "crates/typst-pdf/src/tags/mod.rs", purpose = "Opens a structure group for a start tag.")
        impl.symbol("resolve", file = "crates/typst-pdf/src/tags/resolve/mod.rs", purpose = "Resolves and validates the final tree.")
    ]
    verified_by = [
        impl.file("tests/suite/pdftags/table.typ", purpose = "Table structure tags compared against reference tag trees.")
        impl.file("tests/suite/pdftags/heading.typ", purpose = "Heading structure tags.")
    ]
}

# ===================================================================
# svg and render
# ===================================================================

ael.Component("svg") {
    title = "SVG exporter"
    parent = ref.component("exporters")
    runtime = "in_process_rust_crate"
    statement = "Converts pages or frames into SVG with deduplicated glyphs, gradients, tilings, and images; also renders frames embedded in HTML."
    uses = [
        ael.Use(ref.component("layout")) { purpose = "Consumes `Page` and `PagedDocument`." }
        ael.Use(ref.component("library")) { purpose = "Uses formats." }
        ael.Use(ref.component("engine")) { purpose = "Emits SVG export diagnostics." }
        ael.Use(ref.component("foundations")) { purpose = "Reads smart options." }
        ael.Use(ref.component("layout_model")) { purpose = "Walks frames and frame items." }
        ael.Use(ref.component("visualize")) { purpose = "Converts paints, gradients, tilings, and images." }
        ael.Use(ref.component("text")) { purpose = "Converts glyph outlines." }
        ael.Use(ref.component("model")) { purpose = "Reads link destinations." }
        ael.Use(ref.component("syntax")) { purpose = "Spans for export diagnostics." }
        ael.Use(ref.component("utils")) { purpose = "Hashing for deduplication." }
        ael.Use(ref.component("macros")) { purpose = "Defines SVG format options." }
        ael.Use(ref.component("comemo")) { purpose = "Memoizes image and shape conversion." }
    ]
    forbids = [
        ael.Forbid(ref.component("html")) { reason = "typst-html depends on typst-svg for inline frames; a reverse edge is a crate cycle." }
        ael.Forbid(ref.component("bundle")) { reason = "typst-bundle composes the SVG exporter; a reverse edge is a crate cycle." }
    ]
    satisfies = [ref.requirement("typeset_paged_documents")]
}

impl.Bind(ref.component("svg")) {
    owns = [impl.glob("crates/typst-svg/**", purpose = "SVG conversion of pages and frames.")]
    code = [impl.symbol("SVGRenderer", purpose = "Accumulates deduplicated glyphs, clip paths, gradients, and tilings while writing SVG.")]
}

ext.ExportOp(ref.component("svg"), "export_svg") {
    title = "Export SVG"
    format = "svg"
    consumes = "Page"
    statement = "Converts one page into a standalone SVG string (or merges all pages with a gap)."
    post = ["Identical glyphs, gradients, and images are emitted once and referenced by id."]
}

impl.Bind(ref.component("svg").operation("export_svg")) {
    code = [impl.symbol("svg", purpose = "Converts a page into an SVG string.")]
    verified_by = [impl.file("tests/src/output.rs", purpose = "Integration harness produces SVG for every paged test and checks it against hashed references.")]
}

ael.Component("render") {
    title = "Raster renderer"
    parent = ref.component("exporters")
    runtime = "in_process_rust_crate"
    statement = "Rasterizes pages or frames into tiny-skia pixmaps for PNG export, previews, and the reference-image test suite."
    uses = [
        ael.Use(ref.component("layout")) { purpose = "Consumes `Page` and `PagedDocument`." }
        ael.Use(ref.component("library")) { purpose = "Uses formats." }
        ael.Use(ref.component("engine")) { purpose = "Emits render diagnostics." }
        ael.Use(ref.component("foundations")) { purpose = "Reads smart options." }
        ael.Use(ref.component("layout_model")) { purpose = "Walks frames and frame items." }
        ael.Use(ref.component("visualize")) { purpose = "Rasterizes paints, gradients, tilings, and images." }
        ael.Use(ref.component("text")) { purpose = "Rasterizes glyphs." }
        ael.Use(ref.component("model")) { purpose = "Reads document info." }
        ael.Use(ref.component("syntax")) { purpose = "Spans for diagnostics." }
        ael.Use(ref.component("utils")) { purpose = "Numeric helpers." }
        ael.Use(ref.component("macros")) { purpose = "Defines PNG format options." }
    ]
    forbids = [ael.Forbid(ref.component("bundle")) { reason = "typst-bundle composes the renderer; a reverse edge is a crate cycle." }]
    satisfies = [ref.requirement("typeset_paged_documents")]
}

impl.Bind(ref.component("render")) {
    owns = [impl.glob("crates/typst-render/**", purpose = "Raster rendering of pages and frames.")]
    code = [impl.symbol("RenderOptions", purpose = "Pixel density and page selection for rendering.")]
}

ext.ExportOp(ref.component("render"), "render_png") {
    title = "Render PNG"
    format = "png"
    consumes = "Page"
    statement = "Rasterizes a page at the requested pixels per point into a pixmap that hosts encode as PNG."
    post = ["Output is deterministic for the same page and options, which the reference-image tests rely on."]
}

impl.Bind(ref.component("render").operation("render_png")) {
    code = [impl.symbol("render", file = "crates/typst-render/src/lib.rs", purpose = "Rasterizes a page into a tiny-skia pixmap.")]
    verified_by = [
        impl.file("tests/src/output.rs", purpose = "Integration harness renders every paged test and compares against reference PNGs with a tolerance.")
        impl.symbol("test_compile_png_default_ppi", purpose = "CLI smoke test for the default PNG pixel density.")
    ]
}

# ===================================================================
# bundle
# ===================================================================

ael.Component("bundle") {
    title = "Bundle exporter"
    parent = ref.component("exporters")
    runtime = "in_process_rust_crate"
    statement = "Multi-file output: realizes a bundle into documents and assets, lays out or converts each document, resolves cross-document links, and exports every file into a virtual file system."
    uses = [
        ael.Use(ref.component("html")) { purpose = "Builds and encodes HTML documents in the bundle." }
        ael.Use(ref.component("layout")) { purpose = "Lays out paged documents in the bundle." }
        ael.Use(ref.component("layout_pages")) { purpose = "Calls `layout_document_for_bundle` with a shared locator." }
        ael.Use(ref.component("pdf")) { purpose = "Exports paged documents as PDF with named destinations." }
        ael.Use(ref.component("svg")) { purpose = "Exports paged documents as SVG." }
        ael.Use(ref.component("render")) { purpose = "Exports paged documents as PNG." }
        ael.Use(ref.component("library")) { purpose = "Uses routines and formats." }
        ael.Use(ref.component("engine")) { purpose = "Uses `Engine` and emits bundle diagnostics." }
        ael.Use(ref.component("foundations")) { purpose = "Reads content and style chains." }
        ael.Use(ref.component("introspection")) { purpose = "Builds the bundle introspector for cross-document links." }
        ael.Use(ref.component("model")) { purpose = "Resolves late links across documents." }
        ael.Use(ref.component("syntax")) { purpose = "Paths and spans for bundle diagnostics." }
        ael.Use(ref.component("utils")) { purpose = "Hashing helpers." }
        ael.Use(ref.component("comemo")) { purpose = "Memoizes per-document export." }
    ]
}

impl.Bind(ref.component("bundle")) {
    owns = [impl.glob("crates/typst-bundle/**", purpose = "Bundle realization, cross-document linking, and export.")]
    code = [impl.symbol("Bundle", purpose = "Realized bundle of documents and assets with an introspector.")]
}

ext.ExportOp(ref.component("bundle"), "export_bundle") {
    title = "Export bundle"
    format = "bundle"
    consumes = "Bundle"
    statement = "Exports every document and asset of a compiled bundle into a virtual file system, in parallel, with cross-document links resolved."
    when = [ael.ConfigGate { config = ref.component("library").config("feature_bundle"), any_of = ["on"] }]
    post = ["Each output path appears once; conflicting paths are reported as errors."]
    errors = {
        PathConflict = "Two documents or assets target the same output path."
        ExportError = "A contained document failed to export."
    }
}

impl.Bind(ref.component("bundle").operation("export_bundle")) {
    code = [impl.symbol("export", file = "crates/typst-bundle/src/export.rs", purpose = "Exports all bundle files into a `VirtualFs`.")]
    verified_by = [impl.file("tests/suite/model/asset.typ", purpose = "Bundle assets and documents.")]
}
