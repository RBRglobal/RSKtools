import os
import re

# -- Path setup --------------------------------------------------------------
this_dir = os.path.dirname(os.path.abspath(__file__))

# -- Project information -----------------------------------------------------

project = "RSKtools"
copyright = "2026, RBR"
author = "RBR"
version = "3.7.0"
release = version

# -- General configuration ---------------------------------------------------

extensions = [
    "sphinxcontrib.matlab",
    "sphinx.ext.autodoc",
]

# Point to the root of the MATLAB source tree
matlab_src_dir = os.path.abspath(os.path.join(this_dir, "..", ".."))

# Use the MATLAB domain as the default so we can write
# ``.. autofunction:: RSKopen`` instead of ``.. mat:autofunction:: RSKopen``
primary_domain = "mat"

# Auto-link function names in "See also" sections
matlab_auto_link = "basic"

templates_path = ["_templates"]
exclude_patterns = []

# -- Options for HTML output -------------------------------------------------

# Restyle on the Furo theme per RBR's official Visual Style Guide (RSKTOOLS-478;
# Confluence MRK "Visual style guide"). Palette: RBR red #BA0C2F, dark gray
# #464646, light gray #D3D3D3, near-black #27251F, white. Typeface: Frutiger LT
# Std (licensed; not web-embeddable) with a humanist sans-serif web fallback
# (Source Sans 3) per the guide's web-safe rule.
_RBR_RED = "#BA0C2F"
_RBR_RED_DARK = "#E8556E"  # lifted for contrast on the near-black dark theme
_RBR_DARKGRAY = "#464646"
_RBR_LIGHTGRAY = "#D3D3D3"
_RBR_NEARBLACK = "#27251F"
_RBR_FONT = (
    "'Frutiger LT Std', 'Frutiger', 'Source Sans 3', -apple-system, "
    "BlinkMacSystemFont, 'Segoe UI', sans-serif"
)
_RBR_MONO = "'IBM Plex Mono', ui-monospace, 'SFMono-Regular', monospace"

html_theme = "furo"
html_title = f"RSKtools {release}"
html_favicon = "img/favicon.ico"
html_static_path = ["_static"]
html_css_files = ["custom.css"]
html_show_sourcelink = False
html_show_sphinx = False  # drop the "Made with Sphinx" footer attribution

html_theme_options = {
    "light_logo": "RBR.png",
    "dark_logo": "RBR-white.png",
    "sidebar_hide_name": False,
    "light_css_variables": {
        "color-brand-primary": _RBR_RED,
        "color-brand-content": _RBR_RED,
        "color-brand-visited": _RBR_RED,
        "color-foreground-primary": _RBR_NEARBLACK,
        "color-foreground-secondary": _RBR_DARKGRAY,
        "color-background-border": _RBR_LIGHTGRAY,
        "font-stack": _RBR_FONT,
        "font-stack--monospace": _RBR_MONO,
    },
    "dark_css_variables": {
        "color-brand-primary": _RBR_RED_DARK,
        "color-brand-content": _RBR_RED_DARK,
        "color-brand-visited": _RBR_RED_DARK,
        "color-background-primary": _RBR_NEARBLACK,
        "color-background-secondary": "#1F1D18",
        "color-foreground-primary": "#F4F3F1",
        "color-foreground-secondary": _RBR_LIGHTGRAY,
        "color-background-border": _RBR_DARKGRAY,
        "font-stack": _RBR_FONT,
        "font-stack--monospace": _RBR_MONO,
    },
}

# -- Options for autodoc  ---------------------------------------------------
autodoc_member_order = "bysource"


# -- Reformat MATLAB docstrings for clean RST rendering --------------------

_AUTHOR_RE = re.compile(r"^\s*Author:\s*RBR\b", re.IGNORECASE)
_SECTION_RE = re.compile(
    r"^(Inputs|Outputs?|Example|Syntax|See also|References)\s*:\s*(.*)$",
    re.IGNORECASE,
)
# Match "[Required/Optional] - paramName - desc", "- paramName - desc",
# or just "paramName - desc"
_PARAM_RE = re.compile(
    r"^\s*(?:\[(?:Required|Optional)\]\s*-\s*)?(?:-\s*)?(\w+)\s+-\s+(.*)$"
)
# A line that is ONLY a [Required]/[Optional] label with nothing else
_LABEL_ONLY_RE = re.compile(r"^\s*\[(Required|Optional)\]\s*$")
# A "[Required/Optional] - descriptive text" line that is NOT a parameter
# definition (i.e., the text after the dash is not "paramName - desc").
_LABEL_DESC_RE = re.compile(
    r"^\s*\[(Required|Optional)\]\s*-\s+(.+)$"
)


def _is_continuation(line):
    """True if line is indented text that continues a previous paragraph."""
    return line and line[0] == " " and line.strip()


def _is_indented(line):
    """True if line is indented (starts with whitespace) and non-empty."""
    return bool(line) and line[0] == " " and line.strip() != ""


def _is_separator_line(line):
    """True if line is a non-code separator like 'OR', '-OR-', etc."""
    stripped = line.strip()
    return bool(re.match(r"^-?\s*OR\s*-?$", stripped, re.IGNORECASE))


def _emit_example_section(lines, i, n, out):
    """Wrap Example content in code-block directives."""
    # Collect all remaining lines until next section header
    example_lines = []
    while i < n:
        if _SECTION_RE.match(lines[i]):
            break
        example_lines.append(lines[i])
        i += 1

    # Strip leading/trailing blank lines
    while example_lines and not example_lines[0].strip():
        example_lines.pop(0)
    while example_lines and not example_lines[-1].strip():
        example_lines.pop()

    if not example_lines:
        return i

    # Split into chunks separated by OR/-OR- lines
    chunks = []
    current = []
    for el in example_lines:
        if _is_separator_line(el):
            if current:
                chunks.append(current)
                current = []
            chunks.append(el.strip())  # the separator itself
        else:
            current.append(el)
    if current:
        chunks.append(current)

    for chunk in chunks:
        if isinstance(chunk, str):
            # Separator text like "OR"
            out.append(chunk)
            out.append("")
        else:
            # Code lines — emit as code-block
            out.append(".. code-block:: matlab")
            out.append("")
            for cl in chunk:
                stripped = cl.strip()
                if stripped:
                    out.append("   " + stripped)
                else:
                    out.append("")
            out.append("")

    return i


def _reformat_docstring(app, what, name, obj, options, lines):
    # --- Strip author block ---
    for i, line in enumerate(lines):
        if _AUTHOR_RE.match(line):
            del lines[i:]
            while lines and not lines[-1].strip():
                lines.pop()
            break

    # --- Reformat into clean RST ---
    out = []
    i = 0
    n = len(lines)

    while i < n:
        line = lines[i]

        # Skip standalone [Required]/[Optional] labels
        if _LABEL_ONLY_RE.match(line):
            i += 1
            continue

        # Detect section headers
        m = _SECTION_RE.match(line)
        if m:
            header = m.group(1)
            rest = m.group(2).strip()

            # Normalize header names
            if header.lower().startswith("input"):
                header = "Inputs"
            elif header.lower().startswith("output"):
                header = "Outputs"
            elif header.lower() == "example":
                header = "Example"
            elif header.lower() == "see also":
                header = "See also"
            elif header.lower() == "syntax":
                header = "Syntax"

            out.append("")
            out.append(f"**{header}:**")
            out.append("")

            if rest:
                out.append(rest)

            i += 1

            if header in ("Inputs", "Outputs"):
                i = _parse_params(lines, i, n, out)
            elif header == "Example":
                i = _emit_example_section(lines, i, n, out)
            continue

        # Detect an output-sample lead-in: a line ending in ':' that is
        # followed (after a blank) by a verbatim sample block whose first
        # content line starts with '//' (the RSK2CSV / RSK2ODV header/data
        # examples). Wrap the block in a literal code-block so the tab- and
        # space-aligned columns render verbatim instead of collapsing into a
        # single paragraph.
        if line.rstrip().endswith(":") and not line.strip().startswith(("-", "*")):
            j = i + 1
            while j < n and not lines[j].strip():
                j += 1
            if j < n and lines[j].lstrip().startswith("//"):
                out.append(line.strip())
                out.append("")
                out.append(".. code-block:: text")
                out.append("")
                i = j
                while i < n and not _SECTION_RE.match(lines[i]):
                    cl = lines[i]
                    if cl.strip():
                        out.append("   " + cl.rstrip())
                    else:
                        out.append("")
                    i += 1
                out.append("")
                continue

        out.append(line)
        i += 1

    lines[:] = out


def _parse_params(lines, i, n, out):
    """Parse Inputs/Outputs into uniform bullet-list items with group labels."""
    current_label = None

    while i < n:
        line = lines[i]

        if _SECTION_RE.match(line):
            break

        if not line.strip():
            i += 1
            continue

        # Standalone [Required]/[Optional] label — emit as group header
        if _LABEL_ONLY_RE.match(line):
            label = _LABEL_ONLY_RE.match(line).group(1)
            if label != current_label:
                current_label = label
                out.append(f"*{label}:*")
                out.append("")
            i += 1
            continue

        # "[Optional] - descriptive text" that is NOT a param definition
        ld = _LABEL_DESC_RE.match(line)
        if ld:
            rest_text = ld.group(2).strip()
            if not re.match(r"^(?:-\s*)?\w+\s+-\s+", rest_text):
                label = ld.group(1)
                if label != current_label:
                    current_label = label
                    out.append(f"*{label}:*")
                    out.append("")
                out.append(rest_text)
                out.append("")
                i += 1
                continue

        # Detect label from inline "[Required/Optional] - param - desc"
        label_inline = re.match(r"^\s*\[(Required|Optional)\]", line)
        if label_inline:
            label = label_inline.group(1)
            if label != current_label:
                current_label = label
                out.append(f"*{label}:*")
                out.append("")

        # Try to match a parameter start
        m = _PARAM_RE.match(line)
        if m:
            pname = m.group(1)
            desc_first = m.group(2).strip()
            parts = [desc_first] if desc_first else []
            i += 1
            while i < n:
                cl = lines[i]
                if not cl.strip():
                    i += 1
                    break
                if _PARAM_RE.match(cl):
                    break
                if _LABEL_ONLY_RE.match(cl):
                    break
                if _LABEL_DESC_RE.match(cl):
                    break
                if _SECTION_RE.match(cl):
                    break
                parts.append(cl.strip())
                i += 1
            desc = " ".join(parts)
            out.append(f"- **{pname}** -- {desc}")
            out.append("")
            continue

        # Unrecognized line
        out.append(line.strip())
        i += 1

    return i


def _strip_varargin(app, what, name, obj, options, signature, return_annotation):
    """Remove 'varargin' from function signatures."""
    if signature:
        signature = re.sub(r",\s*varargin", "", signature)
        signature = re.sub(r"varargin,?\s*", "", signature)
    return (signature, return_annotation)


def setup(app):
    app.connect("autodoc-process-docstring", _reformat_docstring)
    app.connect("autodoc-process-signature", _strip_varargin)
