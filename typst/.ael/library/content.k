# typst-library standard library modules: model, text, math, visualize, layout types, and data loading.

import ael
import ael.impl
import ael.ref
import ext

# ===================================================================
# model
# ===================================================================

ael.Component("model") {
    title = "Document model"
    parent = ref.component("library")
    runtime = "in_process_rust_crate"
    statement = "Semantic document elements: document metadata, headings, lists, enums, figures, footnotes, tables, links, references, citations, bibliography, outline, numbering, and forms."
    uses = [
        ref.component("foundations")
        ref.component("library")
        ref.component("engine")
        ref.component("layout_model")
        ref.component("text")
        ref.component("introspection")
        ref.component("visualize")
        ref.component("loading")
        ref.component("math_model")
        ael.Use(ref.component("syntax")) { purpose = "Spans and file paths for bibliography and diagnostics." }
        ael.Use(ref.component("utils")) { purpose = "Hashing and small helpers." }
        ael.Use(ref.component("macros")) { purpose = "Defines model elements and functions." }
        ael.Use(ref.component("comemo")) { purpose = "Memoizes bibliography decoding and citation generation." }
    ]
}

impl.Bind(ref.component("model")) {
    owns = [impl.glob("crates/typst-library/src/model/**", purpose = "Semantic document elements, bibliography, numbering, and outline.")]
    code = [impl.symbol("Works::generate", file = "crates/typst-library/src/model/bibliography.rs", purpose = "Generates citations and the bibliography for all citation groups through hayagriva.")]
}

ael.Operation(ref.component("model"), "generate_citations") {
    title = "Generate citations"
    statement = "Collects every citation group from the introspector and renders citations and the bibliography with the selected CSL style through hayagriva, memoized on the introspector."
    post = [
        "Citation numbering depends on document order from the previous pass, so it settles through the introspection loop."
        "Unknown keys and style errors are reported as diagnostics at the citation."
    ]
    errors = {
        UnknownKey = "A cited key is missing from every loaded bibliography."
        StyleError = "The CSL style cannot be loaded or applied."
    }
    satisfies = [ref.requirement("typeset_paged_documents")]
}

impl.Bind(ref.component("model").operation("generate_citations")) {
    code = [impl.symbol("Works::generate_impl", file = "crates/typst-library/src/model/bibliography.rs", purpose = "`#[comemo::memoize]` citation and bibliography rendering.")]
    verified_by = [
        impl.symbol("test_bibliography_load_builtin_styles", purpose = "Loads every built-in CSL style.")
        impl.file("tests/suite/model/cite.typ", purpose = "Citation forms, grouping, numbering, and errors.")
    ]
}

# ===================================================================
# text
# ===================================================================

ael.Component("text") {
    title = "Text"
    parent = ref.component("library")
    runtime = "in_process_rust_crate"
    statement = "Text elements and properties, the font book, font metadata and variations, languages, raw blocks with syntax highlighting, smart quotes, and decorations."
    uses = [
        ref.component("foundations")
        ref.component("layout_model")
        ref.component("library")
        ref.component("engine")
        ref.component("visualize")
        ref.component("math_model")
        ref.component("loading")
        ref.component("model")
        ael.Use(ref.component("syntax")) { purpose = "Highlights Typst raw blocks and evaluates their spans." }
        ael.Use(ref.component("utils")) { purpose = "Hashing and small helpers." }
        ael.Use(ref.component("macros")) { purpose = "Defines text elements and functions." }
        ael.Use(ref.component("comemo")) { purpose = "Memoizes font instantiation and raw highlighting." }
    ]
}

impl.Bind(ref.component("text")) {
    owns = [impl.glob("crates/typst-library/src/text/**", purpose = "Text elements, fonts, languages, raw blocks, and decorations.")]
    code = [
        impl.symbol("Font", purpose = "Reference-counted parsed font face with metrics and info.")
        impl.symbol("FontBook", purpose = "Searchable metadata for all fonts the World provides.")
    ]
}

# ===================================================================
# math
# ===================================================================

ael.Component("math_model") {
    title = "Math model"
    parent = ref.component("library")
    runtime = "in_process_rust_crate"
    statement = "Math elements (equations, fractions, attachments, roots, matrices, delimiters, accents) and the math IR that resolves an equation before math layout."
    uses = [
        ref.component("foundations")
        ref.component("layout_model")
        ref.component("library")
        ref.component("engine")
        ref.component("text")
        ref.component("introspection")
        ref.component("visualize")
        ref.component("model")
        ael.Use(ref.component("syntax")) { purpose = "Spans for math diagnostics." }
        ael.Use(ref.component("utils")) { purpose = "Hashing and small helpers." }
        ael.Use(ref.component("macros")) { purpose = "Defines math elements and functions." }
        ael.Use(ref.component("comemo")) { purpose = "Tracks inputs for math resolution." }
    ]
}

impl.Bind(ref.component("math_model")) {
    owns = [impl.glob("crates/typst-library/src/math/**", purpose = "Math elements and the math IR.")]
    code = [impl.symbol("resolve_equation", purpose = "Resolves an equation's content into math IR items, realizing it through `Routines`.")]
}

# ===================================================================
# visualize
# ===================================================================

ael.Component("visualize") {
    title = "Visualize"
    parent = ref.component("library")
    runtime = "in_process_rust_crate"
    statement = "Colors, gradients, tilings, strokes, shapes, curves, and images (raster, SVG, and PDF) decoded from bytes the World provides."
    uses = [
        ref.component("foundations")
        ref.component("layout_model")
        ref.component("library")
        ref.component("engine")
        ref.component("text")
        ref.component("introspection")
        ref.component("loading")
        ref.component("model")
        ael.Use(ref.component("syntax")) { purpose = "Spans for image and gradient diagnostics." }
        ael.Use(ref.component("utils")) { purpose = "Hashing and numeric helpers." }
        ael.Use(ref.component("macros")) { purpose = "Defines visual elements and functions." }
        ael.Use(ref.component("comemo")) { purpose = "Memoizes image decoding and gradient sampling." }
    ]
}

impl.Bind(ref.component("visualize")) {
    owns = [impl.glob("crates/typst-library/src/visualize/**", purpose = "Colors, paints, strokes, shapes, curves, and images.")]
    code = [impl.symbol("Image", purpose = "Decoded raster, SVG, or PDF image with format, size, alt text, and scaling.")]
}

ael.Operation(ref.component("visualize"), "decode_image") {
    title = "Decode image"
    statement = "Decodes untrusted image bytes (PNG, JPEG, GIF, WebP, SVG, or a PDF page) into an `Image`, memoized on bytes and options."
    effects = ["allocates"]
    post = ["The decoded image is shared by every use of the same bytes and options within and across compilations."]
    errors = {
        UnknownFormat = "The format cannot be detected from the data or extension."
        DecodeError = "The decoder rejects malformed data; reported as a diagnostic, never a panic."
    }
}

impl.Bind(ref.component("visualize").operation("decode_image")) {
    code = [impl.symbol("Image::new_impl", file = "crates/typst-library/src/visualize/image/mod.rs", purpose = "`#[comemo::memoize]` image construction.")]
    verified_by = [impl.file("tests/suite/visualize/image.typ", purpose = "Image formats, sizing, and decoding errors.")]
}

# ===================================================================
# layout types
# ===================================================================

ael.Component("layout_model") {
    title = "Layout types"
    parent = ref.component("library")
    runtime = "in_process_rust_crate"
    statement = "Geometry and layout vocabulary shared by all phases: lengths, alignments, regions, frames and frame items, pages, grids, stacks, places, and the `layout`/`measure` functions."
    uses = [
        ref.component("foundations")
        ref.component("library")
        ref.component("engine")
        ref.component("text")
        ref.component("visualize")
        ref.component("model")
        ref.component("introspection")
        ael.Use(ref.component("syntax")) { purpose = "Spans on frame items for jump-to-source." }
        ael.Use(ref.component("utils")) { purpose = "Numeric helpers for lengths and ratios." }
        ael.Use(ref.component("macros")) { purpose = "Defines layout elements and functions." }
        ael.Use(ref.component("comemo")) { purpose = "Tracks context and memoizes layout helpers." }
    ]
}

impl.Bind(ref.component("layout_model")) {
    owns = [impl.glob("crates/typst-library/src/layout/**", purpose = "Geometry types, frames, regions, and layout elements.")]
    code = [impl.symbol("Frame", purpose = "Finished layout of one region: size, baseline, and positioned items.")]
}

# ===================================================================
# loading
# ===================================================================

ael.Component("loading") {
    title = "Data loading"
    parent = ref.component("library")
    runtime = "in_process_rust_crate"
    statement = "`read`, `json`, `yaml`, `toml`, `csv`, `xml`, and `cbor`: parse data files obtained through the World or passed as bytes."
    uses = [
        ref.component("foundations")
        ref.component("library")
        ref.component("engine")
        ael.Use(ref.component("syntax")) { purpose = "Resolves paths relative to the calling file and maps parse errors to spans." }
        ael.Use(ref.component("utils")) { purpose = "Small helpers." }
        ael.Use(ref.component("macros")) { purpose = "Defines loading functions." }
        ael.Use(ref.component("comemo")) { purpose = "Tracks World during data loading." }
    ]
}

impl.Bind(ref.component("loading")) {
    owns = [impl.glob("crates/typst-library/src/loading/**", purpose = "Data loading functions.")]
    code = [impl.symbol("DataSource", purpose = "A path resolved through the World or raw bytes.")]
}

ael.Operation(ref.component("loading"), "load_data") {
    title = "Load data"
    statement = "Resolves a `DataSource` to bytes through `World::file` (or uses inline bytes) and parses it into Typst values."
    post = ["Parse errors point into the loaded file when its spans can be mapped."]
    errors = {
        FileError = "World could not provide the file."
        ParseError = "The data is malformed for the requested format."
    }
    preserves = [ref.invariant("world_is_sole_environment")]
}

impl.Bind(ref.component("loading").operation("load_data")) {
    code = [impl.symbol("Load::load", file = "crates/typst-library/src/loading/mod.rs", purpose = "Loads one or many data sources through the World.")]
    verified_by = [impl.file("tests/suite/loading/json.typ", purpose = "JSON loading from paths and bytes, with error spans.")]
}
