#!/usr/bin/env python3
"""Generate 3D meshes from Frostbound's 2D art via ComfyUI TRELLIS2.

Converts ComfyUI's built-in "3d_pixal3d_trellis2_image_to_model" UI workflow
template to API format and runs it per asset, copying each produced GLB into
the project art tree.

Modes
-----
DRY-RUN — the default test path; NO GPU, NO ComfyUI contact. EVERY invocation
is a dry-run unless `--run` is given explicitly:
    python3 run_3d_buildings.py                              # default building set
    python3 run_3d_buildings.py --pack anim_hero3d_test.json
Loads the template + a cached /object_info snapshot (~/comfy_object_info.json),
performs the complete conversion (string node-ref resolution, widget
detection/assignment, API emission), applies the per-asset image override, and
structurally validates the emitted graph (refs resolve, required inputs
covered, widgets present, image node wired, TRELLIS2 switch on). Exit 1 on any
validation error. A bare invocation is always a dry-run.

REAL RUN — full GPU cycle, opt-in via --run (when the GPU is shared with
other services, run it detached; the script restores the GPU owner in
`finally`):
    cd tools && setsid nohup \
        python3 run_3d_buildings.py --pack anim_hero3d_test.json --run \
        > run_3d_buildings.log 2>&1 &

Widget assignment (the robustness fix)
--------------------------------------
A widget is an input that is NOT a converted (link-carrying) slot and NOT an
optional input whose type mirrors one of the node's output types (per
object_info RETURN_TYPES). Required inputs count as widgets even when their
type mirrors an output (PrimitiveInt.value, Save3DAdvanced.width/height,
ComfySwitchNode.switch). When the template's stored widgets_values count
matches the detected widget count we trust the positional zip; when it
mismatches (template drift vs current node schemas — Save3DAdvanced /
RemeshMesh / UnwrapMesh et al) positional alignment is only trusted up to the
first sign of drift: a stored value is kept only while every position so far
is type/range-valid for its widget; from the first invalid/missing position on,
all widgets fall back to schema defaults — never a blind zip (a stale value
can pass range checks yet belong to a different widget, e.g. RemeshMesh's
old smooth_iters=20 landing on precluster_max_verts). Seed control markers (fixed/randomize/increment/...) are stripped
before counting, and converted widget-inputs (e.g. UnwrapMesh.resolution fed
by a PrimitiveInt) are driven by their link, never by the stale stored value.
"""

import argparse
import json
import os
import re
import shutil
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

# --- paths / endpoints -----------------------------------------------------
COMFY = "http://127.0.0.1:8189"
SWITCHER = "http://127.0.0.1:8180"
TEMPLATE_CANDIDATES = [
    Path.home() / "ComfyUI/venv/lib/python3.12/site-packages/"
             "comfyui_workflow_templates_json/templates/"
             "3d_pixal3d_trellis2_image_to_model.json",
    Path.home() / "ComfyUI/user/default/workflows/3d_pixal3d_trellis2_image_to_model.json",
    Path.home() / "ComfyUI/workflows/3d_pixal3d_trellis2_image_to_model.json",
]
OBJECT_INFO_CACHE = Path.home() / "comfy_object_info.json"
COMFY_INPUT = Path.home() / "ComfyUI/input"
COMFY_OUTPUT = Path.home() / "ComfyUI/output"
GAME = Path(__file__).resolve().parent.parent  # project root (this file lives in tools/)
OUT_DIR = GAME / "game/art/buildings_3d"
CLIENT_ID = "frostbound-3d-builder"

# default set (used when no --pack is given); images already staged under
# ComfyUI/input/frostbound/ by earlier manual steps
BUILDINGS = ["tower", "barracks", "farm", "town_hall", "blacksmith", "altars"]
INPUT_SUBDIR = "frostbound"

OUTPUT_NODE_ID = 322          # Save3DAdvanced — the GLB writer in the template
SWITCH_NODE_ID = 316          # PrimitiveBoolean gating the TRELLIS2 branch
SWITCH_CLASS = "ComfySwitchNode"
MAPPINGS_LOG = Path.home() / "frostbound_3d_mappings.log"
SAMPLE_LOG = Path.home() / "frostbound_3d_api_sample.json"

# frontend seed/primitive control markers — never real widget values
CONTROL_MARKERS = {"fixed", "randomize", "increment", "decrement", "constant"}

MISSING = object()  # sentinel: "no default available"


def log(msg):
    print(f"{time.strftime('%H:%M:%S')} {msg}", flush=True)


# --- template / object_info loading ----------------------------------------
def find_template():
    for p in TEMPLATE_CANDIDATES:
        if p.exists():
            return p
    raise FileNotFoundError(
        "template 3d_pixal3d_trellis2_image_to_model.json not found; looked in:\n  "
        + "\n  ".join(str(p) for p in TEMPLATE_CANDIDATES))


def load_cached_object_info():
    if not OBJECT_INFO_CACHE.exists():
        raise FileNotFoundError(
            f"{OBJECT_INFO_CACHE} missing — it is written by a real run once "
            "ComfyUI is up; dry-run needs it (no ComfyUI contact allowed).")
    with open(OBJECT_INFO_CACHE) as f:
        return json.load(f)


def fetch_object_info():
    last = None
    for attempt in range(3):
        try:
            with urllib.request.urlopen(f"{COMFY}/object_info", timeout=20) as r:
                data = json.load(r)
            try:
                OBJECT_INFO_CACHE.write_text(json.dumps(data))
                log(f"cached /object_info -> {OBJECT_INFO_CACHE}")
            except OSError as e:
                log(f"warn: could not cache object_info: {e}")
            return data
        except Exception as e:  # noqa: BLE001
            last = e
            time.sleep(3)
    raise RuntimeError(f"/object_info unreachable after 3 attempts: {last}")


def load_object_info(dry_run):
    if dry_run:
        log(f"dry-run: using cached object_info {OBJECT_INFO_CACHE}")
        return load_cached_object_info()
    try:
        return fetch_object_info()
    except Exception as e:  # noqa: BLE001
        log(f"warn: live /object_info failed ({e}); falling back to cache")
        return load_cached_object_info()


# --- schema helpers ----------------------------------------------------------
def spec_types(spec):
    """Type-string list for one INPUT_TYPES spec entry (spec[0])."""
    if not isinstance(spec, (list, tuple)) or not spec:
        return []
    t0 = spec[0]
    if isinstance(t0, str):
        return [x.strip() for x in t0.split(",")] if "," in t0 else [t0]
    if isinstance(t0, (list, tuple)):
        return [str(x) for x in t0]
    return [str(t0)]


def node_output_types(obj_info, ctype):
    return set(map(str, (obj_info.get(ctype) or {}).get("output") or []))


def node_output_list(obj_info, ctype):
    """Output type list WITH duplicates — slot-range checks need the count,
    a set would collapse e.g. BakeTextureFromVoxel's three IMAGE outputs."""
    return list(map(str, (obj_info.get(ctype) or {}).get("output") or []))


def input_spec(obj_info, ctype, name):
    for section in ("required", "optional"):
        sec = ((obj_info.get(ctype) or {}).get("input") or {}).get(section)
        if isinstance(sec, dict) and name in sec:
            return sec[name]
    return None


def schema_widget_names(obj_info, ctype, linked_names=()):
    """Widget = input that is not a converted (linked) slot and not an optional
    output-mirror passthrough. Required inputs are widgets even when their type
    mirrors an output type (PrimitiveInt.value, Save3DAdvanced.width/height)."""
    info = obj_info.get(ctype) or {}
    outs = node_output_types(obj_info, ctype)
    names = []
    for section in ("required", "optional"):
        sec = (info.get("input") or {}).get(section)
        if not isinstance(sec, dict):
            continue
        for name, spec in sec.items():
            if name in linked_names:
                continue
            if section == "optional" and any(t in outs for t in spec_types(spec)):
                continue
            names.append(name)
    return names


def widget_default(obj_info, ctype, name):
    """Schema default for a widget; first option for combos; MISSING otherwise."""
    spec = input_spec(obj_info, ctype, name)
    if not isinstance(spec, (list, tuple)) or not spec:
        return MISSING
    cfg = spec[1] if len(spec) > 1 and isinstance(spec[1], dict) else {}
    if isinstance(cfg, dict) and "default" in cfg:
        return cfg["default"]
    t0 = spec[0]
    opts = cfg.get("options") if isinstance(cfg, dict) else None
    if opts is None and isinstance(t0, list):
        opts = t0
    if isinstance(opts, (list, tuple)) and opts:
        # combos: pick the family-appropriate option (e.g. UNETLoader ->
        # trellis) instead of blindly the first entry
        val, _note = combo_pick(obj_info, ctype, name, None)
        return val
    return MISSING


def combo_options(spec):
    """Selectable-value list for a COMBO-like widget spec, else None.
    Covers both shapes: options in cfg["options"] and spec[0] as the list;
    dynamic-combo options are dicts with a 'key'."""
    if not isinstance(spec, (list, tuple)) or not spec:
        return None
    t0 = spec[0]
    cfg = spec[1] if len(spec) > 1 and isinstance(spec[1], dict) else {}
    opts = cfg.get("options") if isinstance(cfg, dict) else None
    if opts is None and isinstance(t0, list):
        opts = t0
    if isinstance(opts, (list, tuple)) and opts:
        return list(opts)
    return None


def combo_values(opts):
    """Scalar selectable values for a combo option list."""
    return [o.get("key") if isinstance(o, dict) else o for o in opts]


def combo_pick(obj_info, ctype, name, stored):
    """Best option for a combo widget; substitution policy for stale values.

    If `stored` is a valid option it is returned unchanged. Otherwise pick
    the best available option instead of passing the stale value through:
      * UNETLoader.unet_name: prefer an option containing 'trellis'
        (case-insensitive) — the 3d template ships a stale pixal3d file name
        and this install only has trellis_2_int8_convrot.safetensors
      * generic: an option matched by exactly one distinctive stem token
        ('family match'); ambiguous or no match -> first option
    Returns (value, note_or_None)."""
    opts = combo_options(input_spec(obj_info, ctype, name))
    if not opts:
        return stored, None
    vals = combo_values(opts)
    if stored is not None and stored in vals:
        return stored, None
    if ctype == "UNETLoader" and name == "unet_name":
        cand = [o for o in vals if "trellis" in str(o).lower()]
        if len(cand) == 1:
            return (cand[0],
                    f"stale {stored!r} -> {cand[0]!r} "
                    "(UNETLoader: trellis preference)")
    stem = re.sub(r"\.[^.]*$", "", str(stored)) if stored is not None else ""
    toks = sorted((t for t in re.split(r"[^0-9a-zA-Z]+", stem) if len(t) > 3),
                  key=len, reverse=True)
    for t in toks:
        cand = [o for o in vals if t.lower() in str(o).lower()]
        if len(cand) == 1:
            return (cand[0],
                    f"stale {stored!r} -> {cand[0]!r} (family match '{t}')")
        if len(cand) > 1:
            break  # ambiguous — stop probing tokens
    return (vals[0],
            f"stale {stored!r} -> {vals[0]!r} "
            "(first option; no family match)")


def dynamic_subinputs(obj_info, ctype, assigned):
    """Required sub-inputs of a selected COMFY_DYNAMICCOMBO_V3 option.

    The server marks the selected option's required sub-inputs as required
    under PREFIXED prompt keys '<combo>.<sub>' (RemeshMesh sign_mode='solid'
    -> 'sign_mode.fill'/'sign_mode.qef'): comfy_api DynamicCombo finalization
    (finalize_prefix) builds the required set that way, and bare 'fill'/'qef'
    keys are IGNORED — sending them flat is exactly what made the real run
    fail validation ("Required input is missing: fill").
    Returns {prefixed_name: spec} for sub-inputs not already covered by
    `assigned` (a bare key does NOT count as covered)."""
    sec = (obj_info.get(ctype) or {}).get("input") or {}
    out = {}
    for name, val in assigned.items():
        spec = None
        for section in ("required", "optional"):
            s = sec.get(section)
            if isinstance(s, dict) and name in s:
                spec = s[name]
                break
        if not isinstance(spec, (list, tuple)) or not spec:
            continue
        cfg = spec[1] if len(spec) > 1 and isinstance(spec[1], dict) else {}
        opts = cfg.get("options") if isinstance(cfg, dict) else None
        if not (isinstance(opts, list) and opts and isinstance(opts[0], dict)):
            continue
        sel = next((o for o in opts
                    if isinstance(o, dict) and o.get("key") == val), None)
        if not sel:
            continue
        subreq = ((sel.get("inputs") or {}).get("required")) or {}
        for sname, sspec in subreq.items():
            pkey = f"{name}.{sname}"
            if pkey not in assigned and pkey not in out:
                out[pkey] = sspec
    return out


def zero_for_type(spec):
    """Type-appropriate zero for a spec with no default (last resort)."""
    t0 = spec[0] if isinstance(spec, (list, tuple)) and spec else ""
    t = t0 if isinstance(t0, str) else ""
    if "BOOLEAN" in t:
        return False
    if "INT" in t:
        return 0
    if "FLOAT" in t:
        return 0.0
    return ""


def expand_dynamic_subinputs(obj_info, ctype, nid, out, notes):
    """Assign dynamic-combo sub-inputs missing from `out` (mutates in place).
    Keys are the server-required prefixed form '<combo>.<sub>'.
    Uses the object_info default; if none exists, a type-appropriate zero
    (logged loudly). Covers RemeshMesh solid -> sign_mode.fill/qef."""
    for sname, sspec in dynamic_subinputs(obj_info, ctype, out).items():
        cfg = (sspec[1] if isinstance(sspec, (list, tuple)) and len(sspec) > 1
               and isinstance(sspec[1], dict) else {})
        if isinstance(cfg, dict) and "default" in cfg:
            out[sname] = cfg["default"]
            notes.append(f"{sname}={cfg['default']!r} (dynamic-combo default)")
            log(f"  dynamic sub-input {ctype}({nid})[{sname}] <- "
                f"{cfg['default']!r} (option default; prefixed wire key)")
        else:
            z = zero_for_type(sspec)
            out[sname] = z
            notes.append(f"{sname}={z!r} (no default; type zero)")
            log(f"  dynamic sub-input {ctype}({nid})[{sname}] <- {z!r} "
                "(NO default; type zero)")


def value_ok(obj_info, ctype, name, v):
    """Is stored value `v` type/range-valid for widget `name`? (mismatch path)"""
    spec = input_spec(obj_info, ctype, name)
    if not isinstance(spec, (list, tuple)) or not spec:
        return True  # unknown input: trust it
    t0 = spec[0]
    cfg = spec[1] if len(spec) > 1 and isinstance(spec[1], dict) else {}
    if t0 in ("INT", "FLOAT"):
        if isinstance(v, bool):
            return False
        if isinstance(v, str):
            try:
                v = float(v) if t0 == "FLOAT" else int(float(v))
            except ValueError:
                return False
        if not isinstance(v, (int, float)):
            return False
        if isinstance(cfg, dict):
            if "min" in cfg and v < cfg["min"]:
                return False
            if "max" in cfg and v > cfg["max"]:
                return False
        return True
    if t0 == "BOOLEAN":
        return isinstance(v, bool)
    if t0 == "STRING":
        return isinstance(v, str)
    if t0 == "COLOR":
        return isinstance(v, str) and (v.startswith("#") or v.replace("_", "").isalnum())
    if t0 == "COMBO":
        opts = cfg.get("options") if isinstance(cfg, dict) else None
        if opts is None and isinstance(t0, list):
            opts = t0
        if opts is None and isinstance(t0, str) and "," in t0:
            opts = [x.strip() for x in t0.split(",")]
        return opts is None or v in opts
    if t0 == "COMFY_DYNAMICCOMBO_V3":
        opts = cfg.get("options") if isinstance(cfg, dict) else None
        if isinstance(opts, list) and opts and isinstance(opts[0], dict):
            return any(v == o.get("key") for o in opts)
        return True
    if t0 == "LOAD_3D":
        return isinstance(v, dict) or v == ""
    return True  # unknown widget type: trust the stored value


def assign_widgets(obj_info, ctype, widget_names, stored, nid, notes):
    """Map the template's widgets_values onto detected widget names.

    Aligned counts -> positional zip (the frontend saved them in widget order).
    Mismatched counts -> keep a stored value only where type/range-valid for
    that widget, else schema default; log every substitution.
    COMBO stored values that are NOT among the node's current object_info
    options are substituted with the best available option (combo_pick) —
    never passed through stale.
    Finally, required sub-inputs of a selected COMFY_DYNAMICCOMBO_V3 option
    (RemeshMesh sign_mode='solid' -> sign_mode.fill/sign_mode.qef, the
    server-required prefixed wire keys) are required at API level: any not
    covered gets the object_info default, or a type-appropriate zero when
    no default exists (logged loudly).
    """
    def fix_combo(name, v):
        v2, note = combo_pick(obj_info, ctype, name, v)
        if note:
            log(f"  COMBO substitution {ctype}({nid}).{name}: {note}")
            notes.append(note)
        return v2

    vals = [v for v in (stored or [])
            if not (isinstance(v, str) and v.strip().lower() in CONTROL_MARKERS)]
    out = {}
    if not widget_names:
        if vals:
            if ctype == SWITCH_CLASS:
                log(f"  switch widget value {vals!r} for {ctype}({nid}) "
                    "not assigned: the `switch` input is link-converted "
                    "(the driver node decides the branch — see switch note)")
            else:
                log(f"  stale widgets dropped for {ctype}({nid}): {vals!r} "
                    "(all inputs are links/outputs — nothing to assign)")
        return out
    if len(vals) == len(widget_names):
        for name, v in zip(widget_names, vals):
            out[name] = fix_combo(name, v)
        expand_dynamic_subinputs(obj_info, ctype, nid, out, notes)
        return out
    # count mismatch: trust positions only until the first sign of drift
    diverged = False
    for i, name in enumerate(widget_names):
        v = vals[i] if i < len(vals) else None
        if not diverged and i < len(vals) and value_ok(obj_info, ctype, name, v):
            out[name] = fix_combo(name, v)
            notes.append(f"{name}={v!r} (stored)")
        else:
            diverged = True
            d = widget_default(obj_info, ctype, name)
            if d is not MISSING:
                out[name] = d
                notes.append(f"{name}={d!r} (schema default; stored={v!r})")
            else:
                notes.append(f"{name}: no stored value and no schema default — omitted")
    expand_dynamic_subinputs(obj_info, ctype, nid, out, notes)
    log(f"  widget mismatch {ctype}({nid}): stored {len(vals)} vs schema "
        f"{len(widget_names)} -> {'; '.join(notes)}")
    return out


# --- UI workflow -> API format ----------------------------------------------
def ui_to_api(template, obj_info):
    """Convert a ComfyUI UI workflow to API format. Returns (api, mappings)."""
    nodes = {n["id"]: n for n in template["nodes"]}
    links = {L[0]: (L[1], L[2]) for L in template["links"]}  # link_id -> (from_node, from_slot)

    # keep only the subgraph feeding the output node
    node_inputs = {n["id"]: [i.get("link") for i in n.get("inputs", [])
                             if i.get("link") is not None] for n in template["nodes"]}
    link_src = {L[0]: L[1] for L in template["links"]}
    keep, stack = set(), [OUTPUT_NODE_ID]
    while stack:
        nid = stack.pop()
        if nid in keep or nid not in nodes:
            continue
        keep.add(nid)
        for lk in node_inputs.get(nid, []):
            if lk in link_src:
                stack.append(link_src[lk])
    log(f"reachable nodes from {OUTPUT_NODE_ID}: {len(keep)}")

    api, mappings = {}, {}
    for nid in sorted(keep):
        n = nodes[nid]
        nt = n.get("type")
        if nt not in obj_info:
            continue  # Note / MarkdownNote are UI-only, never in the API prompt
        linked = {i["name"] for i in n.get("inputs", []) if i.get("link") is not None}
        wnames = schema_widget_names(obj_info, nt, linked)
        notes = []
        lits = assign_widgets(obj_info, nt, wnames, n.get("widgets_values"), nid, notes)
        inputs = dict(lits)
        for inp in n.get("inputs", []):
            lk = inp.get("link")
            if lk is None or lk not in links:
                continue
            src, slot = links[lk]
            # ComfyUI looks up prompt[o_id] with the RAW ref — it must be the
            # string node id, exactly like the frontend's graphToPrompt emits.
            inputs[inp["name"]] = [str(src), int(slot)]
        api[str(nid)] = {"class_type": nt, "inputs": inputs}
        if nt == SWITCH_CLASS:
            # switch values are MEANINGFUL — never silently dropped: record
            # how the selection is decided (link-driven vs widget-driven).
            # Full resolution happens later in validate_api.
            sw_in = inputs.get("switch")
            stored_sw = (n.get("widgets_values") or [None])[0]
            if isinstance(sw_in, list):
                log(f"  switch {nt}({nid}): link-driven from node "
                    f"{sw_in[0]} (slot {sw_in[1]}); template-stored widget "
                    f"value {stored_sw!r} is not part of the API prompt — "
                    "the driver node's value decides")
                notes.append(f"switch link-driven from node {sw_in[0]}; "
                             f"stored widget {stored_sw!r} unused in API "
                             "format")
            else:
                log(f"  switch {nt}({nid}): widget-driven, selection="
                    f"{sw_in!r} (template-stored value kept)")
                notes.append(f"switch widget-driven = {sw_in!r}")
        mappings[nid] = {
            "class_type": nt,
            "widgets_values": n.get("widgets_values"),
            "schema_widgets": wnames,
            "assigned": lits,
            "notes": notes,
            "mode": "zip" if len(widgets_values_safe(n)) == len(wnames) else "reconciled",
        }
    return api, mappings


def widgets_values_safe(n):
    return [v for v in (n.get("widgets_values") or [])
            if not (isinstance(v, str) and v.strip().lower() in CONTROL_MARKERS)]


# --- switch routing (output-path reachability) -------------------------------
def resolve_switch_selection(api, nid):
    """(selection, how) for a ComfySwitchNode's `switch` input.

    The template wires `switch` from a PrimitiveBoolean driver (link-driven)
    or stores it as a widget (widget-driven, e.g. 248 "Remove background").
    Returns (None, reason) when unresolvable."""
    node = api.get(nid)
    if not node:
        return None, "node missing from prompt"
    sw = node["inputs"].get("switch")
    if isinstance(sw, bool):
        return sw, "widget"
    if isinstance(sw, list) and len(sw) == 2 and isinstance(sw[0], str):
        src = api.get(sw[0])
        if src is None:
            return None, f"switch link targets missing node {sw[0]!r}"
        if src["class_type"] != "PrimitiveBoolean":
            return None, (f"switch link source {sw[0]} is "
                          f"{src['class_type']}, not PrimitiveBoolean")
        v = src["inputs"].get("value")
        if not isinstance(v, bool):
            return None, f"PrimitiveBoolean({sw[0]}) has no boolean 'value'"
        return v, f"link -> PrimitiveBoolean({sw[0]}).value={v}"
    return None, f"switch input {sw!r} is neither bool nor link"


def _is_source_anchor(class_type):
    """A node the 3D chain legitimately starts from: the input image or a
    model loader."""
    return (class_type == "LoadImage" or class_type.startswith("Load")
            or "Loader" in class_type)


def _reaches_anchor(api, nid, seen=None):
    seen = seen if seen is not None else set()
    if nid not in api or nid in seen:
        return False
    seen.add(nid)
    if _is_source_anchor(api[nid]["class_type"]):
        return True
    for v in api[nid]["inputs"].values():
        if isinstance(v, list) and len(v) == 2 and isinstance(v[0], str):
            if _reaches_anchor(api, v[0], seen):
                return True
    return False


def switch_template_intent(obj_info, template, nid):
    """Template-stored widget value for a widget-driven switch's `switch`
    widget; None for link-driven switches or when not recoverable."""
    n = next((n for n in template.get("nodes", [])
              if n.get("id") == int(nid)), None)
    if not n or n.get("type") != SWITCH_CLASS:
        return None
    linked = {i["name"] for i in n.get("inputs", []) if i.get("link") is not None}
    if "switch" in linked:
        return None
    wnames = schema_widget_names(obj_info, SWITCH_CLASS, linked)
    vals = widgets_values_safe(n)
    if len(vals) == len(wnames) and "switch" in wnames:
        return dict(zip(wnames, vals)).get("switch")
    return None


def switches_on_output_path(api):
    """ComfySwitchNode ids reachable from the output node walking inputs
    upstream (the nodes whose routing decides whether the 3D chain runs)."""
    switches, seen = [], set()
    stack = [str(OUTPUT_NODE_ID)]
    while stack:
        nid = stack.pop()
        if nid in seen or nid not in api:
            continue
        seen.add(nid)
        if api[nid]["class_type"] == SWITCH_CLASS:
            switches.append(nid)
        for v in api[nid]["inputs"].values():
            if isinstance(v, list) and len(v) == 2 and isinstance(v[0], str):
                stack.append(v[0])
    return sorted(switches, key=int)


def switch_routing_errors(api, obj_info, template):
    """Structural reachability check for switch routing on the output path.

    Every ComfySwitchNode encountered walking inputs upstream from the output
    node must:
      * have a resolvable selection (widget bool, or link to a PrimitiveBoolean)
      * route to a WIRED branch that reaches back toward LoadImage / a model
        loader (no dead branch on the output path)
      * hold the selection that keeps the 3D chain active: link-driven
        switches must resolve to True (TRELLIS2 branch), widget-driven
        switches must keep the template's stored value.
    Returns error strings naming the offending node ids."""
    errors = []
    for nid in switches_on_output_path(api):
        sel, how = resolve_switch_selection(api, nid)
        if sel is None:
            errors.append(f"{nid} {SWITCH_CLASS}: switch selection "
                          f"unresolvable ({how})")
            continue
        if how == "widget":
            intent = switch_template_intent(obj_info, template, nid)
            if intent is not None and sel != intent:
                errors.append(
                    f"{nid} {SWITCH_CLASS}: switch={sel!r} but the template "
                    f"intends {intent!r} — wrong branch on the output path")
        elif sel is not True:
            errors.append(
                f"{nid} {SWITCH_CLASS}: selection resolves to {sel} via "
                f"{how} — TRELLIS2 branch requires True")
        branch = "on_true" if sel else "on_false"
        bv = api[nid]["inputs"].get(branch)
        if not (isinstance(bv, list) and len(bv) == 2 and isinstance(bv[0], str)):
            errors.append(f"{nid} {SWITCH_CLASS}: selected branch {branch!r} "
                          "is not wired (dead branch on the output path)")
            continue
        if not _reaches_anchor(api, bv[0]):
            errors.append(
                f"{nid} {SWITCH_CLASS}: selected branch {branch!r} (node "
                f"{bv[0]}) never reaches LoadImage/a model loader")
    return errors


# --- structural validation ---------------------------------------------------
def validate_api(api, obj_info, template, expect_images):
    """Structural checks on the emitted API graph. Returns a list of errors."""
    errors = []
    nodes = {n["id"]: n for n in template["nodes"]}
    ids = set(api)

    def ref_ok(nid, iname, v):
        if v is None:
            errors.append(f"{nid}.{iname}: None value")
            return
        if isinstance(v, list) and len(v) == 2:
            rid, slot = v
            if not isinstance(rid, str):
                errors.append(f"{nid}.{iname}: ref id {rid!r} not a string "
                              "(ComfyUI does prompt[o_id] with the raw ref)")
                return
            if rid not in ids:
                errors.append(f"{nid}.{iname}: ref to missing node {rid!r}")
                return
            outs = node_output_list(obj_info, api[rid]["class_type"])
            if not isinstance(slot, int) or slot < 0 or slot >= len(outs):
                errors.append(f"{nid}.{iname}: slot {slot!r} out of range for "
                              f"{rid} ({len(outs)} outputs)")

    for nid, node in api.items():
        ct = node["class_type"]
        if ct not in obj_info:
            errors.append(f"{nid}: class_type {ct!r} unknown to object_info")
            continue
        for iname, v in node["inputs"].items():
            ref_ok(nid, iname, v)
            if isinstance(v, list):
                continue  # link ref — checked by ref_ok
            # COMBO membership: a stale template value that is not among the
            # node's current object_info options must never pass through
            # (failure class 1 of the real run). LoadImage.image is the
            # intentional staged-file override; the cached object_info may
            # predate staging.
            opts = combo_options(input_spec(obj_info, ct, iname))
            if not opts:
                continue
            if expect_images and nid in expect_images \
                    and iname == "image" and v == expect_images[nid]:
                continue
            allowed = combo_values(opts)
            if v not in allowed:
                errors.append(
                    f"{nid} {ct}.{iname}: value {v!r} not in node options — "
                    f"stale template value ({len(allowed)} available, e.g. "
                    f"{allowed[0]!r})")
        # required inputs: wired, literal, or covered by a schema default
        req = ((obj_info[ct].get("input") or {}).get("required")) or {}
        for iname in req:
            if iname in node["inputs"]:
                continue
            if widget_default(obj_info, ct, iname) is MISSING:
                errors.append(f"{nid} {ct}: required input {iname!r} missing "
                              "and has no schema default")
        # required sub-inputs of a selected dynamic combo (RemeshMesh
        # solid -> sign_mode.fill/sign_mode.qef): ComfyUI requires the
        # PREFIXED keys present in the prompt — a schema default alone does
        # not satisfy it, and flat (unprefixed) keys are ignored (failure
        # class 2 of the real run)
        literals = {k: v for k, v in node["inputs"].items()
                    if not isinstance(v, list)}
        for sname in dynamic_subinputs(obj_info, ct, literals):
            errors.append(f"{nid} {ct}.{sname}: required dynamic-combo "
                          "sub-input missing (selected option requires it; "
                          "prefixed wire key)")
        # every detected widget must end up in the prompt
        n = nodes.get(int(nid))
        if n is not None:
            linked = {i["name"] for i in n.get("inputs", []) if i.get("link") is not None}
            for w in schema_widget_names(obj_info, ct, linked):
                if w not in node["inputs"]:
                    errors.append(f"{nid} {ct}: widget {w!r} not assigned")

    # graph-level expectations
    if str(OUTPUT_NODE_ID) not in api:
        errors.append(f"output node {OUTPUT_NODE_ID} (Save3DAdvanced) missing")
    else:
        out_node = api[str(OUTPUT_NODE_ID)]
        if out_node["class_type"] != "Save3DAdvanced":
            errors.append(f"output node {OUTPUT_NODE_ID} is {out_node['class_type']}, "
                          "expected Save3DAdvanced")
        if not isinstance(out_node["inputs"].get("model_3d"), list):
            errors.append(f"output node {OUTPUT_NODE_ID}: model_3d not wired")
    sw = api.get(str(SWITCH_NODE_ID))
    if sw is None or sw["inputs"].get("value") is not True:
        errors.append(f"switch node {SWITCH_NODE_ID} value is not True (TRELLIS2 branch off)")
    # every ComfySwitchNode on the output path routes to the live TRELLIS2
    # chain (reachability + intended selection)
    errors.extend(switch_routing_errors(api, obj_info, template))
    li_nodes = [nid for nid, n in api.items() if n["class_type"] == "LoadImage"]
    if not li_nodes:
        errors.append("no LoadImage node in the graph — input image not wired")
    for nid in li_nodes:
        img = api[nid]["inputs"].get("image")
        expected = expect_images.get(nid)
        if not isinstance(img, str) or not img:
            errors.append(f"{nid} LoadImage: image input not set")
        elif expected is not None and img != expected:
            errors.append(f"{nid} LoadImage: image={img!r}, expected {expected!r}")
        elif not expected:
            errors.append(f"{nid} LoadImage: no expected image supplied")
    # every api node must be reachable from the output node
    links = {L[0]: (L[1], L[2]) for L in template["links"]}
    node_inputs = {n["id"]: [i.get("link") for i in n.get("inputs", [])
                             if i.get("link") is not None] for n in template["nodes"]}
    link_src = {L[0]: L[1] for L in template["links"]}
    seen, stack = set(), [OUTPUT_NODE_ID]
    while stack:
        nid = stack.pop()
        if nid in seen or nid not in nodes:
            continue
        seen.add(nid)
        for lk in node_inputs.get(nid, []):
            if lk in link_src:
                stack.append(link_src[lk])
    for nid in api:
        if int(nid) not in seen:
            errors.append(f"{nid}: node in prompt but unreachable from output")
    return errors


# --- artifact dumps -----------------------------------------------------------
def dump_artifacts(api, mappings):
    try:
        SAMPLE_LOG.write_text(json.dumps(api, indent=2))
        log(f"saved sample API workflow to {SAMPLE_LOG}")
    except OSError as e:
        log(f"warn: sample write failed: {e}")
    try:
        with open(MAPPINGS_LOG, "w") as f:
            f.write("# run_3d_buildings.py widget mappings\n")
            f.write("# mode: zip = counts aligned, positional zip trusted; "
                    "reconciled = count mismatch, per-widget default fallback\n")
            for nid, m in sorted(mappings.items()):
                if not m["schema_widgets"] and not m["widgets_values"]:
                    continue
                f.write(f"\n[{nid}] {m['class_type']}  mode={m['mode']}\n")
                f.write(f"    widgets_values={m['widgets_values']}\n")
                f.write(f"    schema_widgets={m['schema_widgets']}\n")
                f.write(f"    assigned={m['assigned']}\n")
                for note in m["notes"]:
                    f.write(f"    note: {note}\n")
        log(f"wrote widget mappings ({len(mappings)} nodes) to {MAPPINGS_LOG}")
    except OSError as e:
        log(f"warn: mappings write failed: {e}")


# --- asset packs ---------------------------------------------------------------
def load_pack(path):
    """Pack json = driver config: {"category", "subdir", "output_dir",
    "assets": [{"name", "image"}]}. Returns (assets, subdir, out_dir)."""
    with open(path) as f:
        pack = json.load(f)
    assets = pack.get("assets") or []
    if not assets:
        raise ValueError(f"pack {path} has no assets")
    subdir = pack.get("subdir") or INPUT_SUBDIR
    out_dir = Path(pack.get("output_dir") or OUT_DIR)
    return assets, subdir, out_dir


def default_assets():
    return ([{"name": b, "image": str(COMFY_INPUT / INPUT_SUBDIR / f"{b}.png")}
             for b in BUILDINGS], INPUT_SUBDIR, OUT_DIR)


def stage_image(src, subdir, name):
    """Copy an asset's source image into ComfyUI/input/<subdir>/<name>.png."""
    dst = COMFY_INPUT / subdir / f"{name}.png"
    dst.parent.mkdir(parents=True, exist_ok=True)
    src_p = Path(src)
    if not src_p.exists():
        raise FileNotFoundError(f"asset image missing: {src}")
    if src_p.resolve() != dst.resolve():
        shutil.copy2(src_p, dst)
    return f"{subdir}/{name}.png"


# --- ComfyUI queue plumbing (real runs only) ----------------------------------
def gpu_switch(which):
    # GPU hand-off service contract (POST /switch):
    # {"service": "llama"|"comfyui", "hours": <optional>}; unknown service
    # names are rejected with 400. No token file/env -> auth disabled.
    req = urllib.request.Request(f"{SWITCHER}/switch", method="POST",
                                 data=json.dumps({"service": which}).encode(),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=15) as r:
        resp = json.load(r)
    if resp.get("status") not in ("switched", "busy"):
        raise RuntimeError(f"gpu switch to {which} refused: {resp}")
    return resp


def ensure_comfy():
    try:
        with urllib.request.urlopen(f"{SWITCHER}/status", timeout=5) as r:
            st = json.load(r)
        if st.get("active") == "comfyui":
            log("GPU already on comfyui")
            return False
    except Exception:  # noqa: BLE001
        pass
    log("gpu switch -> comfyui")
    gpu_switch("comfyui")
    for _ in range(60):
        time.sleep(5)
        try:
            with urllib.request.urlopen(f"{COMFY}/system_stats", timeout=5) as r:
                json.load(r)
            log("comfyui reachable")
            return True
        except Exception:  # noqa: BLE001
            pass
    raise RuntimeError("ComfyUI did not come up after gpu switch")


def _node_error_text(j):
    """Human-readable node_errors from a ComfyUI validation rejection."""
    parts = []
    ne = j.get("node_errors")
    if isinstance(ne, dict):
        for nid, entry in ne.items():
            if isinstance(entry, str):
                parts.append(f"node {nid}: {entry}")
                continue
            if not isinstance(entry, dict):
                continue
            errs = entry.get("errors")
            if isinstance(errs, list):
                for e in errs:
                    msg = e.get("message") if isinstance(e, dict) else e
                    parts.append(f"node {nid}: {msg}")
            elif isinstance(errs, str):
                parts.append(f"node {nid}: {errs}")
    err = j.get("error")
    if isinstance(err, dict) and err.get("message"):
        parts.append(str(err["message"]))
    return "; ".join(parts)


def queue_prompt(api):
    data = json.dumps({"prompt": api, "client_id": CLIENT_ID}).encode()
    req = urllib.request.Request(f"{COMFY}/prompt", method="POST", data=data,
                                 headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        # ComfyUI returns HTTP 400 + {"error": ..., "node_errors": ...} when
        # validation fails — the prompt was NOT queued. Raise immediately
        # with the node error text instead of treating it as queued.
        body = e.read().decode("utf-8", errors="replace")
        try:
            detail = _node_error_text(json.loads(body))
        except (ValueError, AttributeError):
            detail = ""
        raise RuntimeError(
            f"ComfyUI REJECTED the prompt (HTTP {e.code}) — NOT queued. "
            f"{detail or body[:2000]}") from None


def scan_glb():
    out = {}
    for root, _dirs, files in os.walk(COMFY_OUTPUT):
        for fn in files:
            if fn.lower().endswith(".glb"):
                p = Path(root) / fn
                out[str(p)] = p.stat().st_mtime
    return out


def queue_wait(prompt_id, timeout_s=3600):
    t0 = time.time()
    last_len = -1
    while time.time() - t0 < timeout_s:
        time.sleep(10)
        try:
            with urllib.request.urlopen(f"{COMFY}/history/{prompt_id}", timeout=10) as r:
                hist = json.load(r)
        except Exception:  # noqa: BLE001
            continue
        if prompt_id in hist:
            h = hist[prompt_id]
            status = (h.get("status") or {}).get("status_str")
            msgs = (h.get("status") or {}).get("messages") or []
            errors = [m for m in msgs if isinstance(m, (list, tuple)) and m and m[0] == "execution_error"]
            if errors:
                err = errors[0][1] if len(errors[0]) > 1 else {}
                raise RuntimeError(f"execution_error: {err.get('node_type')} {err.get('exception_message')}")
            if status == "success":
                return h
            if status in ("error", "cancelled"):
                raise RuntimeError(f"prompt finished with status {status}")
            n = len(h.get("outputs", {}))
            if n != last_len:
                last_len = n
                log(f"  {prompt_id[:8]} running ({int(time.time()-t0)}s, {n} nodes done)")
    raise RuntimeError(f"prompt {prompt_id} timed out after {timeout_s}s")


def apply_trellis2_override(api):
    """Force the TRELLIS2 branch. The template ships PrimitiveBoolean
    (SWITCH_NODE_ID, "Boolean (Switch to Trellis2)") = False — Pixal3D mode —
    which is internally inconsistent for a TRELLIS2 run. Its value drives the
    `switch` inputs of ComfySwitchNodes 314/315/318 via links, so True routes
    conditioning (-> Trellis2Conditioning) and the UNet (-> trellis_2 UNETLoader)
    to the sources that feed Save3DAdvanced. Returns True when applied."""
    sw = api.get(str(SWITCH_NODE_ID))
    if not sw or sw["class_type"] != "PrimitiveBoolean":
        return False
    sw["inputs"]["value"] = True
    return True


def assert_output_executed(pid, h):
    """Runtime guard: the GLB writer MUST appear in the history outputs.
    ComfyUI silently drops outputs whose validation fails and still reports
    'success' — a history without the output node means the graph
    short-circuited (the fake-success failure class of the real run)."""
    outputs = h.get("outputs") or {}
    if str(OUTPUT_NODE_ID) not in outputs:
        raise RuntimeError(
            f"output node never executed — graph short-circuited: history "
            f"{pid[:8]} recorded {len(outputs)} node output(s) but node "
            f"{OUTPUT_NODE_ID} (Save3DAdvanced) is absent")


def log_history_summary(pid, h, n_graph_nodes):
    """Log what ACTUALLY executed after queue_wait success — a trivial
    subgraph must never again masquerade as success silently."""
    outputs = h.get("outputs") or {}
    status = h.get("status") or {}
    msgs = status.get("messages") or []
    log(f"  history {pid[:8]}: {len(outputs)} node output(s) recorded, "
        f"{len(msgs)} message(s)")
    for m in msgs:
        if isinstance(m, (list, tuple)) and m and m[0] == "execution_success":
            continue
        log(f"  history message: {m}")
    if len(outputs) == 0:
        log(f"  WARNING: ZERO outputs recorded for {pid} — the graph likely "
            "did not execute meaningfully; treat this run as suspect")
    elif len(outputs) < n_graph_nodes:
        log(f"  note: {len(outputs)} output nodes vs {n_graph_nodes} graph "
            "nodes (only output-producing nodes appear in history)")


# --- main ----------------------------------------------------------------------
def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--pack", help="driver pack json (assets to convert)")
    ap.add_argument("--run", action="store_true",
                    help="OPT-IN real GPU run (gpu switch + ComfyUI queue). "
                         "Without this flag every invocation is a dry-run.")
    ap.add_argument("--dry-run", action="store_true",
                    help="explicit offline conversion + validation (same as "
                         "the default; kept for readability in logs/scripts)")
    ap.add_argument("--only", help="comma-separated asset/building names to process")
    args = ap.parse_args()

    # dry-run is the default test path: nothing touches the GPU unless --run
    dry_run = not args.run
    if args.dry_run and args.run:
        log("FATAL: --dry-run and --run are mutually exclusive")
        sys.exit(2)
    if args.run:
        log("NOTE: --run given — this WILL switch the GPU and queue ComfyUI jobs")

    if args.only:
        only = {s.strip() for s in args.only.split(",") if s.strip()}
    else:
        only = None

    if args.pack:
        assets, subdir, out_dir = load_pack(args.pack)
        if only:
            assets = [a for a in assets if a["name"] in only]
            if not assets:
                log(f"FATAL: --only matched nothing in pack")
                sys.exit(2)
    else:
        assets, subdir, out_dir = default_assets()
        if only:
            assets = [a for a in assets if a["name"] in only]

    log(f"mode: {'DRY-RUN (offline)' if dry_run else 'REAL RUN (GPU cycle)'}; "
        f"{len(assets)} asset(s): {[a['name'] for a in assets]}; out: {out_dir}")

    template = json.loads(find_template().read_text())
    obj_info = load_object_info(dry_run)
    log(f"object_info: {len(obj_info)} node classes")

    api, mappings = ui_to_api(template, obj_info)

    # force the TRELLIS2 branch (the template ships the switch off)
    if apply_trellis2_override(api):
        log(f"switch node {SWITCH_NODE_ID} (PrimitiveBoolean) widget "
            "'value' -> True (TRELLIS2; template ships False=Pixal3D — it "
            "drives the switch inputs of 314/315/318)")

    # per-asset image override targets (LoadImage node -> staged filename)
    expect_images = {}
    for nid, node in api.items():
        if node["class_type"] == "LoadImage":
            expect_images[nid] = f"{subdir}/{assets[0]['name']}.png"

    if dry_run:
        # apply the override for the first asset, then validate the whole graph
        for nid in expect_images:
            api[nid]["inputs"]["image"] = expect_images[nid]
        dump_artifacts(api, mappings)
        errors = validate_api(api, obj_info, template, expect_images)
        if errors:
            log(f"DRY-RUN FAILED — {len(errors)} problem(s):")
            for e in errors:
                log(f"  - {e}")
            sys.exit(1)
        log(f"DRY-RUN PASS: {len(api)} nodes, graph structurally valid "
            f"(refs resolve, required inputs covered incl. prefixed "
            f"dynamic-combo sub-inputs, widgets present, LoadImage wired -> "
            f"{expect_images}, TRELLIS2 switch on, output-path switch "
            f"routing + reachability checked)")
        sys.exit(0)

    # ---- real run: GPU cycle -------------------------------------------------
    switched = False
    produced = []
    try:
        switched = ensure_comfy()
        out_dir.mkdir(parents=True, exist_ok=True)
        for asset in assets:
            name = asset["name"]
            img = stage_image(asset["image"], subdir, name)
            log(f"--- asset {name} (LoadImage={img}) ---")
            api_b = json.loads(json.dumps(api))
            for nid in expect_images:
                api_b[nid]["inputs"]["image"] = img
            before = scan_glb()
            resp = queue_prompt(api_b)
            pid = resp.get("prompt_id")
            log(f"queued {pid}")
            try:
                hist = queue_wait(pid)
                assert_output_executed(pid, hist)
            except Exception as e:  # noqa: BLE001
                log(f"FAILED {name}: {e}")
                continue
            log_history_summary(pid, hist, len(api_b))
            after = scan_glb()
            new = [p for p, mt in after.items() if before.get(p) != mt or p not in before]
            if not new:
                log(f"no new GLB produced for {name}")
                continue
            newest = max(new, key=lambda p: after[p])
            dest = out_dir / f"{name}.glb"
            shutil.copy2(newest, dest)
            produced.append(name)
            log(f"saved {newest} -> {dest}")
    except Exception as e:  # noqa: BLE001
        log(f"FATAL: {e}")
    finally:
        if switched:
            try:
                gpu_switch("llama")
                log("GPU switched back to llama")
            except Exception as e:  # noqa: BLE001
                log(f"GPU switch-back FAILED: {e} — flip it at :8180!")
    log(f"=== done: produced {len(produced)}/{len(assets)}: {produced} ===")
    sys.exit(0 if len(produced) == len(assets) else 1)


if __name__ == "__main__":
    main()