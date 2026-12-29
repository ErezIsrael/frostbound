#!/usr/bin/env python3
"""Negative + sanity tests for run_3d_buildings.validate_api.

Failure classes from the real GPU runs that must be caught offline:
  1. stale COMBO value  — UNETLoader.unet_name 'pixal3d_int8_convrot.safetensors'
     (the template's stored value; this install has trellis_2_int8_convrot)
  2. missing required dynamic-combo sub-input — RemeshMesh sign_mode='solid'
     without sign_mode.fill/sign_mode.qef ("Required input is missing")
  3. FLAT (unprefixed) dynamic-combo sub-inputs — the real root cause of the
     Dec-25 fake success: the server requires '<combo>.<sub>' keys; bare
     fill/qef are ignored, outputs 164/207/208/226/235/322 fail validation,
     ComfyUI runs only the surviving trivial previews and reports success
  4. wrong switch routing — a flipped switch on the output path must fail
     validation (reachability/intent check)
  5. silent short-circuit at runtime — history without the Save3DAdvanced
     output node must raise, never masquerade as success

Offline only: uses ~/comfy_object_info.json and the installed template; no
ComfyUI contact, no GPU. Run: python3 test_run_3d_buildings.py
"""

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run_3d_buildings as R  # noqa: E402

OI = json.loads(R.OBJECT_INFO_CACHE.read_text())
EMPTY_TEMPLATE = {"nodes": [], "links": []}


def validate(api, expect_images=None):
    return R.validate_api(api, OI, EMPTY_TEMPLATE, expect_images or {})


def real_graph():
    """The real converted template with the TRELLIS2 override + staged image,
    exactly as main() builds it for a dry-run."""
    template = json.loads(R.find_template().read_text())
    api, _mappings = R.ui_to_api(template, OI)
    assert R.apply_trellis2_override(api)
    expect = {nid: "frostbound/tower.png"
              for nid, n in api.items() if n["class_type"] == "LoadImage"}
    for nid in expect:
        api[nid]["inputs"]["image"] = expect[nid]
    return template, api, expect


def test_stale_combo_value():
    """Failure class 1: UNETLoader with the template's stale unet_name."""
    api = {"319": {"class_type": "UNETLoader",
                   "inputs": {"unet_name": "pixal3d_int8_convrot.safetensors",
                              "weight_dtype": "default"}}}
    errs = validate(api)
    hit = [e for e in errs if "319" in e and "UNETLoader.unet_name" in e
           and "not in node options" in e]
    assert hit, f"stale combo value NOT caught: {errs}"
    print(f"PASS stale-combo caught: {hit[0]}")


def test_missing_required_dynamic_subinput():
    """Failure class 2: RemeshMesh solid without the required prefixed
    sub-input keys at all."""
    api = {"241": {"class_type": "RemeshMesh",
                   "inputs": {"mesh": ["1", 0], "resolution": 768,
                              "sign_mode": "solid", "band": 1.0,
                              "project_back": 0.0, "fix_poles": False,
                              "smooth_iters": 0, "drop_small_components": 0.01,
                              "precluster_max_verts": 20000000}}}
    errs = validate(api)
    fill = [e for e in errs if "241" in e and "sign_mode.fill" in e]
    qef = [e for e in errs if "241" in e and "sign_mode.qef" in e]
    assert fill and qef, f"missing fill/qef NOT caught: {errs}"
    print(f"PASS missing-required caught: {fill[0]} | {qef[0]}")


def test_flat_dynamic_subinputs_rejected():
    """Failure class 3 (the Dec-25 root cause): fill/qef present but FLAT.
    The server requires prefixed '<combo>.<sub>' keys and ignores bare ones,
    so validation must reject them."""
    api = {"241": {"class_type": "RemeshMesh",
                   "inputs": {"mesh": ["1", 0], "resolution": 768,
                              "sign_mode": "solid", "band": 1.0,
                              "project_back": 0.0, "fix_poles": False,
                              "smooth_iters": 0, "drop_small_components": 0.01,
                              "precluster_max_verts": 20000000,
                              "fill": 20.0, "qef": False}}}
    errs = validate(api)
    hit = [e for e in errs if "241" in e and "sign_mode.fill" in e
           and "missing" in e]
    assert hit, f"flat (unprefixed) fill/qef NOT rejected: {errs}"
    print(f"PASS flat-keys rejected: {hit[0]}")


def test_real_template_substitutes_and_validates():
    """Positive: the real conversion substitutes the stale UNETLoader value,
    fills the RemeshMesh dynamic sub-inputs under their PREFIXED wire keys,
    and validates clean (we run the FULL validate_api on the real graph)."""
    template, api, expect = real_graph()
    # substitution happened
    unet = api["319"]["inputs"]["unet_name"]
    assert unet == "trellis_2_int8_convrot.safetensors", unet
    # dynamic sub-inputs present under prefixed keys, flat keys gone
    rem = api["241"]["inputs"]
    assert rem.get("sign_mode.fill") == 20.0, rem
    assert rem.get("sign_mode.qef") is False, rem
    assert "fill" not in rem and "qef" not in rem, \
        "flat dynamic-combo keys must not be emitted"
    # DecimateMesh placement_mode='midpoint' needs no sub-inputs
    assert api["186"]["inputs"]["placement_mode"] == "midpoint"

    errs = R.validate_api(api, OI, template, expect)
    assert not errs, f"real graph validation failed:\n" + "\n".join(errs)
    print(f"PASS real template: unet_name -> {unet}, "
          f"sign_mode.fill/qef = {rem['sign_mode.fill']}/{rem['sign_mode.qef']} "
          f"(prefixed), {len(api)} nodes validate clean")


def test_switch_values_on_output_path():
    """Every ComfySwitchNode on the output path holds the correct selection:
    314/315/318 are link-driven from PrimitiveBoolean 316 (must be True =
    TRELLIS2); 248 (Remove background) is widget-driven and keeps the
    template-stored True."""
    template, api, expect = real_graph()
    switches = R.switches_on_output_path(api)
    assert switches == ["248", "314", "315", "318"], switches
    for nid in ("314", "315", "318"):
        sel, how = R.resolve_switch_selection(api, nid)
        assert sel is True, f"switch {nid} selection {sel!r} ({how})"
        assert how.startswith("link"), f"switch {nid} expected link-driven: {how}"
        assert "316" in how, how
    sel, how = R.resolve_switch_selection(api, "248")
    assert sel is True and how == "widget", (sel, how)
    # driver itself
    assert api[str(R.SWITCH_NODE_ID)]["inputs"]["value"] is True
    # the reachability check passes on the correct graph
    assert not R.switch_routing_errors(api, OI, template), \
        R.switch_routing_errors(api, OI, template)
    errs = R.validate_api(api, OI, template, expect)
    assert not errs, "\n".join(errs)
    print(f"PASS switch values on output path {switches} all correct "
          "(314/315/318 -> True via 316 link; 248 -> True widget)")


def test_flipped_switch_fails_validation():
    """Negative: flipping any output-path switch fails validation."""
    template, api, expect = real_graph()

    # flip the TRELLIS2 driver: 314/315/318 route to the Pixal3D branch
    api[str(R.SWITCH_NODE_ID)]["inputs"]["value"] = False
    errs = R.validate_api(api, OI, template, expect)
    hit = [e for e in errs if "TRELLIS2 branch requires True" in e]
    assert len(hit) == 3, f"316 flip NOT caught by 3 switches: {errs}"
    print(f"PASS 316 flip caught: {hit[0]}")

    # restore, then flip the widget-driven background-removal switch
    api[str(R.SWITCH_NODE_ID)]["inputs"]["value"] = True
    api["248"]["inputs"]["switch"] = False
    errs = R.validate_api(api, OI, template, expect)
    hit = [e for e in errs if "248" in e and "template intends" in e]
    assert hit, f"248 flip NOT caught: {errs}"
    print(f"PASS 248 flip caught: {hit[0]}")


def test_runtime_output_guard():
    """Failure class 5: a 'successful' history without the Save3DAdvanced
    output node must raise 'graph short-circuited' — never pass silently."""
    h_short = {"outputs": {"302": {}, "303": {}},
               "status": {"status_str": "success"}}
    try:
        R.assert_output_executed("82a90ace-0000", h_short)
        raise AssertionError("guard did NOT raise on short-circuited history")
    except RuntimeError as e:
        assert "short-circuited" in str(e) and "82a90ace" in str(e), e
        print(f"PASS runtime guard raises: {e}")
    h_ok = {"outputs": {str(R.OUTPUT_NODE_ID): {"gltf": []}},
            "status": {"status_str": "success"}}
    R.assert_output_executed("82a90ace-0000", h_ok)  # must not raise
    print("PASS runtime guard accepts executed output node")


if __name__ == "__main__":
    test_stale_combo_value()
    test_missing_required_dynamic_subinput()
    test_flat_dynamic_subinputs_rejected()
    test_real_template_substitutes_and_validates()
    test_switch_values_on_output_path()
    test_flipped_switch_fails_validation()
    test_runtime_output_guard()
    print("ALL TESTS PASS")