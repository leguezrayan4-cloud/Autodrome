#!/usr/bin/env python3
"""
AUTODROME — Audit technique automatisé et fiabilisé des modèles USDZ (v2).

Analyse les 3 modèles actifs (CC BY 4.0) et les 2 modèles supplémentaires
compatibles (CC BY 4.0) à l'aide d'OpenUSD (`pxr`) sans jamais modifier les
fichiers USDZ originaux.

Améliorations v2 :
  - Vérification explicite de `metersPerUnit` / `upAxis` (défini vs défaut).
  - Décomposition des transformations monde (translation, échelle, composition).
  - Comparaison de 3 boîtes englobantes (complète, meshes seuls, hors parasites).
  - Indices d'orientation (axe longitudinal, roues, feux) sans supposition visuelle.
  - Détection anti-faux-positifs des pièces automobiles + niveaux de confiance.
  - Mesures exactes vs estimations (triangles après triangulation, arité des faces).
  - Audit complet matériaux/textures (maps PBR, 1x1, inutilisées, transparence,
    émissivité, incohérences de colorSpace/valeurs).
  - Code de sortie non nul si un modèle ne peut pas être audité.

Modes :
  - Standard (CI / machine avec `usd-core`) : audit complet OpenUSD + conteneur.
  - `--container-only` : inspection du conteneur ZIP/USDZ et des textures
    uniquement (sans inventer les données géométriques ou de hiérarchie).
"""

from __future__ import annotations

import argparse
import datetime as dt
import io
import json
import math
import re
import sys
import zipfile
from collections import Counter
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

try:
    from PIL import Image

    HAS_PIL = True
except ImportError:
    HAS_PIL = False

try:
    from pxr import Gf, Sdf, Usd, UsdGeom, UsdShade

    HAS_PXR = True
    PXR_IMPORT_ERROR: Optional[str] = None
except Exception as exc:  # pragma: no cover - dépend de l'environnement
    HAS_PXR = False
    PXR_IMPORT_ERROR = f"{type(exc).__name__}: {exc}"


TARGET_MODELS: List[Dict[str, str]] = [
    {
        "id": "corvette_c8_active",
        "label": "Chevrolet Corvette C8 Stingray (2019)",
        "path": "Resources/Vehicles/2019_Chevrolet_Corvette_C8_Stingray.usdz",
        "status": "actif",
        "license": "CC BY 4.0",
        "note": "Modèle actuellement actif dans l'application.",
    },
    {
        "id": "lexus_lfa_active",
        "label": "Lexus LFA (2011)",
        "path": "Resources/Vehicles/lexus_lfa_patrol.usdz",
        "status": "actif",
        "license": "CC BY 4.0",
        "note": "Modèle actuellement actif dans l'application.",
    },
    {
        "id": "mclaren_solus_gt_active",
        "label": "McLaren Solus GT (2023)",
        "path": "Resources/Vehicles/mclaren_solus_gt.usdz",
        "status": "actif",
        "license": "CC BY 4.0",
        "note": "Modèle actuellement actif dans l'application (monoplace avec canopy).",
    },
    {
        "id": "mclaren_mp4_27_f1_todo",
        "label": "McLaren MP4-27 F1",
        "path": "Resources/Models_USDZ_TODO/mclaren_mp4_27_f1.usdz",
        "status": "supplementaire_cc_by_4_0",
        "license": "CC BY 4.0",
        "note": "Modèle supplémentaire compatible licence, non intégré à l'application.",
    },
    {
        "id": "mclaren_ultimate_vgt_todo",
        "label": "McLaren Ultimate VGT",
        "path": "Resources/Models_USDZ_TODO/mclaren_ultimate_vgt.usdz",
        "status": "supplementaire_cc_by_4_0",
        "license": "CC BY 4.0",
        "note": "Modèle supplémentaire compatible licence, non intégré à l'application.",
    },
]

EXCLUDED_NC_MODELS = [
    "Resources/Models_USDZ_TODO/corvette_c8.usdz",
    "Resources/Models_USDZ_TODO/lexus_lfa.usdz",
    "Resources/Models_USDZ_TODO/mclaren_p1_gt_longtail.usdz",
]

# Convention cible AUTODROME (documentée, jamais appliquée automatiquement).
AUTODROME_TARGET_CONVENTION = {
    "root_name": "Vehicle_Root",
    "meters_per_unit": 1.0,
    "up_axis": "+Y",
    "forward_axis": "-Z",
    "right_axis": "+X",
    "origin": "Centre de l'empattement au niveau du sol (Y = 0)",
}

# Règles de détection avec motifs d'inclusion ET d'exclusion (anti-faux-positifs).
PART_RULES: Dict[str, Dict[str, Any]] = {
    "wheels": {
        "label": "Roues (ensemble)",
        "include": [
            r"\bwheels?\b",
            r"wheel[_\-\s]?(fl|fr|rl|rr|lf|rf|lr|l|r|front|rear|f|r|[0-9])",
            r"(fl|fr|rl|rr|lf|rf|lr)[_\-\s]?wheel",
            r"\broue",
        ],
        "exclude": [
            r"steering",
            r"\bsteer",
            r"flywheel",
            r"wheelarch",
            r"wheel_?arch",
            r"wheel_?well",
            r"wheelwell",
            r"wheelhouse",
            r"volant",
        ],
    },
    "tires": {
        "label": "Pneus",
        "include": [r"\btires?\b", r"\btyres?\b", r"tire_", r"tyre_", r"_tire", r"_tyre", r"pneu", r"sidewall", r"tread"],
        "exclude": [],
    },
    "rims": {
        "label": "Jantes",
        "include": [r"\brims?\b", r"rim_", r"_rim", r"jante", r"spoke", r"alloy"],
        "exclude": [r"trim", r"prime", r"prim\b"],
    },
    "brake_discs": {
        "label": "Disques de frein",
        "include": [r"brake[_\-\s]?dis[ck]", r"\bdis[ck]s?\b", r"\brotor", r"brakedisc", r"brakedisk"],
        "exclude": [],
    },
    "calipers": {
        "label": "Étriers de frein",
        "include": [r"caliper", r"calliper", r"étrier", r"etrier", r"brake[_\-\s]?cal"],
        "exclude": [],
    },
    "lug_nuts": {
        "label": "Écrous de roue",
        "include": [r"lug[_\-\s]?nut", r"\bnuts?\b", r"ecrou", r"écrou", r"center[_\-\s]?lock"],
        "exclude": [],
    },
    "doors": {
        "label": "Portes",
        "include": [r"\bdoors?\b", r"door_", r"_door", r"porte"],
        "exclude": [r"door[_\-\s]?handle", r"door[_\-\s]?card", r"indoor"],
    },
    "hood": {
        "label": "Capot avant",
        "include": [r"\bhood\b", r"bonnet", r"capot"],
        "exclude": [],
    },
    "trunk": {
        "label": "Coffre / capot moteur",
        "include": [r"\btrunk\b", r"\bboot\b", r"coffre", r"tailgate", r"engine[_\-\s]?cover"],
        "exclude": [],
    },
    "canopy_cockpit": {
        "label": "Canopy / cockpit",
        "include": [r"canopy", r"cockpit", r"hatch"],
        "exclude": [],
    },
    "glass_windows": {
        "label": "Vitres / pare-brise",
        "include": [r"glass", r"window", r"windshield", r"windscreen", r"vitre", r"visor"],
        "exclude": [r"glass_?house"],
    },
    "headlights": {
        "label": "Phares / feux avant",
        "include": [r"head[_\-\s]?light", r"headlamp", r"front[_\-\s]?light", r"\bdrl\b", r"phare", r"light[_\-\s]?f\b"],
        "exclude": [r"tail", r"rear", r"brake"],
    },
    "taillights_brakes": {
        "label": "Feux arrière / stop",
        "include": [r"tail[_\-\s]?light", r"rear[_\-\s]?light", r"brake[_\-\s]?light", r"stoplight", r"stop[_\-\s]?light", r"light[_\-\s]?r\b"],
        "exclude": [r"head"],
    },
    "lights_generic": {
        "label": "Éclairages génériques (avant/arrière à vérifier)",
        "include": [r"\blights?\b", r"\blamps?\b"],
        "exclude": [r"head[_\-\s]?light", r"headlamp", r"tail[_\-\s]?light", r"rear[_\-\s]?light", r"brake[_\-\s]?light", r"front[_\-\s]?light", r"weight", r"lightweight"],
    },
    "steering_wheel": {
        "label": "Volant",
        "include": [r"steering[_\-\s]?wheel", r"\bsteering\b", r"\bsteer\b", r"volant"],
        "exclude": [],
    },
    "seats": {
        "label": "Sièges / baquets",
        "include": [r"\bseats?\b", r"siège", r"siege", r"baquet", r"bucket[_\-\s]?seat"],
        "exclude": [r"seatbelt", r"seat_?belt"],
    },
    "interior": {
        "label": "Habitacle",
        "include": [r"interior", r"cabin", r"\bdash", r"console", r"gauge", r"carpet", r"habitacle"],
        "exclude": [],
    },
    "engine_mechanical": {
        "label": "Moteur / mécanique",
        "include": [r"engine", r"motor", r"exhaust", r"muffler", r"intake", r"turbo", r"suspension", r"coil", r"spring", r"chassis", r"radiator"],
        "exclude": [r"engine[_\-\s]?cover"],
    },
    "body_paint_carbon_trim": {
        "label": "Carrosserie / aéro / finition",
        "include": [r"\bbody\b", r"paint", r"carbon", r"aero", r"wing", r"spoiler", r"diffuser", r"splitter", r"bumper", r"fender", r"skirt", r"\btrim\b", r"badge", r"logo", r"mirror"],
        "exclude": [],
    },
}

PARASITIC_NAME_PATTERNS = [
    re.compile(pat, re.IGNORECASE)
    for pat in [
        r"^plane([_\-\.]\d+)?$",
        r"shadow[_\-\s]?plane",
        r"\bshadow\b",
        r"\bground\b",
        r"\bfloor\b",
        r"\bbackdrop\b",
        r"\bstage\b",
        r"\bgrid\b",
        r"\bcamera\b",
        r"\blight\b",
        r"\benv\b",
    ]
]

USD_EXTENSIONS = (".usd", ".usda", ".usdc")
IMAGE_EXTENSIONS = (".png", ".jpg", ".jpeg", ".webp", ".tga", ".bmp", ".exr", ".hdr")


def fmt_bytes(num_bytes: int) -> str:
    value = float(num_bytes)
    for unit in ("o", "Kio", "Mio", "Gio"):
        if value < 1024.0 or unit == "Gio":
            return f"{value:.2f} {unit}" if unit != "o" else f"{int(value)} o"
        value /= 1024.0
    return f"{num_bytes} o"


def round_list(values: Any, digits: int = 4) -> List[float]:
    return [round(float(v), digits) for v in values]


def safe_value(val: Any) -> Any:
    if val is None:
        return None
    if isinstance(val, (bool, int, float, str)):
        return val
    if hasattr(val, "path"):
        return str(val.path)
    if HAS_PXR and isinstance(val, (Gf.Vec2f, Gf.Vec2d, Gf.Vec3f, Gf.Vec3d, Gf.Vec4f, Gf.Vec4d)):
        return round_list(val, 4)
    if HAS_PXR and isinstance(val, Sdf.AssetPath):
        return val.path or val.resolvedPath
    return str(val)


def normalize_tex_ref(tex_ref: str) -> str:
    return tex_ref.replace("\\", "/").lstrip("./")


def inspect_container(usdz_path: Path) -> Dict[str, Any]:
    info: Dict[str, Any] = {
        "file_size_bytes": usdz_path.stat().st_size,
        "file_size_human": fmt_bytes(usdz_path.stat().st_size),
        "zip_entry_count": 0,
        "usd_layers": [],
        "textures": [],
        "texture_count": 0,
        "texture_total_bytes": 0,
        "textures_1x1": [],
        "other_entries": [],
        "container_warnings": [],
    }
    try:
        with zipfile.ZipFile(usdz_path, "r") as zf:
            infolist = zf.infolist()
            info["zip_entry_count"] = len(infolist)
            for idx, entry in enumerate(infolist):
                lower = entry.filename.lower()
                if entry.compress_type != 0:
                    info["container_warnings"].append(
                        f"Entrée compressée (compress_type={entry.compress_type}) : {entry.filename} "
                        "(USDZ requiert normalement STORE / non compressé)."
                    )
                if lower.endswith(USD_EXTENSIONS):
                    header = zf.read(entry)[:16]
                    if header.startswith(b"PXR-USDC"):
                        fmt = "USDC (binaire Crate)"
                    elif header.startswith(b"#usda"):
                        fmt = "USDA (texte ASCII)"
                    else:
                        fmt = f"Inconnu ({header[:8]!r})"
                    info["usd_layers"].append(
                        {
                            "name": entry.filename,
                            "index": idx,
                            "size_bytes": entry.file_size,
                            "size_human": fmt_bytes(entry.file_size),
                            "compress_type": entry.compress_type,
                            "format": fmt,
                        }
                    )
                elif lower.endswith(IMAGE_EXTENSIONS):
                    tex_entry: Dict[str, Any] = {
                        "name": entry.filename,
                        "normalized_name": normalize_tex_ref(entry.filename),
                        "ext": Path(entry.filename).suffix.lower(),
                        "size_bytes": entry.file_size,
                        "size_human": fmt_bytes(entry.file_size),
                        "width": None,
                        "height": None,
                        "mode": None,
                        "is_1x1": False,
                    }
                    if HAS_PIL:
                        try:
                            data = zf.read(entry)
                            with Image.open(io.BytesIO(data)) as img:
                                tex_entry["width"] = img.width
                                tex_entry["height"] = img.height
                                tex_entry["mode"] = img.mode
                                if img.width == 1 and img.height == 1:
                                    tex_entry["is_1x1"] = True
                                    info["textures_1x1"].append(entry.filename)
                        except Exception as exc:
                            tex_entry["image_error"] = str(exc)
                    info["textures"].append(tex_entry)
                    info["texture_total_bytes"] += entry.file_size
                else:
                    info["other_entries"].append(
                        {"name": entry.filename, "size_bytes": entry.file_size}
                    )
            info["texture_count"] = len(info["textures"])
            info["textures"].sort(key=lambda t: -t["size_bytes"])
            if info["usd_layers"] and info["usd_layers"][0]["index"] != 0:
                info["container_warnings"].append(
                    "La première entrée du conteneur USDZ n'est pas le fichier USD principal."
                )
    except zipfile.BadZipFile as exc:
        info["container_warnings"].append(f"Archive USDZ invalide : {exc}")
    return info


def _input_has_authored_value(inp: Any) -> bool:
    """Vérifie de façon compatible OpenUSD 0.26.11 si un UsdShade.Input a une valeur définie."""
    if not inp:
        return False
    attr = inp.GetAttr()
    return bool(attr and attr.HasAuthoredValue())


def extract_shader_input(shader: Any, input_name: str) -> Dict[str, Any]:
    inp = shader.GetInput(input_name)
    if not inp:
        return {}
    has_authored = _input_has_authored_value(inp)
    has_connected = bool(inp.HasConnectedSource())
    if not has_authored and not has_connected:
        return {}
    result: Dict[str, Any] = {}
    if has_connected:
        conn_result = UsdShade.ConnectableAPI.GetConnectedSources(inp)
        sources = conn_result[0] if isinstance(conn_result, tuple) else conn_result
        links = []
        for src in sources or []:
            if not src or not getattr(src, "source", None):
                continue
            src_prim = src.source.GetPrim()
            if not src_prim or not src_prim.IsValid():
                continue
            src_shader = UsdShade.Shader(src_prim)
            src_info: Dict[str, Any] = {
                "source_prim": str(src_prim.GetPath()),
                "source_name": str(getattr(src, "sourceName", "")),
                "source_id": (
                    str(src_shader.GetIdAttr().Get())
                    if src_shader and src_shader.GetIdAttr() and src_shader.GetIdAttr().Get() is not None
                    else None
                ),
            }
            if src_shader:
                file_inp = src_shader.GetInput("file")
                if file_inp:
                    file_val = file_inp.Get()
                    if file_val:
                        src_info["texture_file"] = safe_value(file_val)
                cs_inp = src_shader.GetInput("sourceColorSpace")
                if cs_inp:
                    cs_val = cs_inp.Get()
                    if cs_val is not None:
                        src_info["color_space"] = str(cs_val)
                st_inp = src_shader.GetInput("st")
                if st_inp and st_inp.HasConnectedSource():
                    st_conn = UsdShade.ConnectableAPI.GetConnectedSources(st_inp)
                    st_sources = st_conn[0] if isinstance(st_conn, tuple) else st_conn
                    if st_sources and getattr(st_sources[0], "source", None):
                        uv_prim = st_sources[0].source.GetPrim()
                        if uv_prim and uv_prim.IsValid():
                            uv_shader = UsdShade.Shader(uv_prim)
                            varname_inp = uv_shader.GetInput("varname") if uv_shader else None
                            uv_var = varname_inp.Get() if varname_inp else None
                            if uv_var is not None:
                                src_info["uv_primvar"] = str(uv_var)
            links.append(src_info)
        if links:
            result["connected_sources"] = links
    if has_authored:
        val = inp.Get()
        if val is not None:
            result["value"] = safe_value(val)
    return result


def inspect_materials(stage: Any, container_textures: List[Dict[str, Any]]) -> Tuple[List[Dict[str, Any]], List[str], Dict[str, Any]]:
    materials: List[Dict[str, Any]] = []
    referenced_textures: set[str] = set()
    tracked_inputs = [
        "diffuseColor",
        "emissiveColor",
        "metallic",
        "roughness",
        "clearcoat",
        "clearcoatRoughness",
        "opacity",
        "opacityThreshold",
        "ior",
        "normal",
        "occlusion",
        "useSpecularWorkflow",
    ]
    map_counts: Counter[str] = Counter()
    transparent_materials: List[str] = []
    emissive_materials: List[str] = []
    inconsistent_materials: List[Dict[str, Any]] = []

    for prim in stage.Traverse():
        if prim.GetTypeName() != "Material":
            continue
        mat = UsdShade.Material(prim)
        mat_data: Dict[str, Any] = {
            "path": str(prim.GetPath()),
            "name": prim.GetName(),
            "shaders": [],
            "surface_shader": None,
            "inputs": {},
            "textures_used": [],
            "flags": [],
            "inconsistencies": [],
        }
        surface_output = mat.GetSurfaceOutput()
        surface_shader = None
        if surface_output and surface_output.HasConnectedSource():
            conn = UsdShade.ConnectableAPI.GetConnectedSource(surface_output)
            shader = conn[0] if conn and len(conn) >= 1 else None
            if shader:
                src_prim = shader.GetPrim()
                if src_prim and src_prim.IsValid():
                    surface_shader = UsdShade.Shader(src_prim)
        if surface_shader:
            mat_data["surface_shader"] = {
                "path": str(surface_shader.GetPath()),
                "id": str(surface_shader.GetIdAttr().Get() or ""),
            }
            for inp_name in tracked_inputs:
                val = extract_shader_input(surface_shader, inp_name)
                if val:
                    mat_data["inputs"][inp_name] = val
                    links = val.get("connected_sources", [])
                    if links:
                        map_counts[inp_name] += 1
                    for link in links:
                        tex = link.get("texture_file")
                        if tex:
                            referenced_textures.add(str(tex))
                            if str(tex) not in mat_data["textures_used"]:
                                mat_data["textures_used"].append(str(tex))
                        cs = (link.get("color_space") or "").lower()
                        if inp_name == "normal" and cs == "srgb":
                            mat_data["inconsistencies"].append("normal_map_en_srgb")
                        if inp_name in ("roughness", "metallic", "occlusion") and cs == "srgb":
                            mat_data["inconsistencies"].append(f"{inp_name}_map_en_srgb")
                        if inp_name == "diffuseColor" and cs == "raw":
                            mat_data["inconsistencies"].append("diffuse_map_en_raw")

            inps = mat_data["inputs"]
            # Transparence
            op = inps.get("opacity", {})
            if "connected_sources" in op:
                mat_data["flags"].append("transparent_map")
            elif isinstance(op.get("value"), (int, float)) and op["value"] < 0.999:
                mat_data["flags"].append(f"transparent_scalar({op['value']})")
            if any(f.startswith("transparent") for f in mat_data["flags"]):
                transparent_materials.append(mat_data["name"])

            # Émissivité
            em = inps.get("emissiveColor", {})
            if "connected_sources" in em:
                mat_data["flags"].append("emissive_map")
            elif isinstance(em.get("value"), list) and any(v > 0.001 for v in em["value"]):
                mat_data["flags"].append(f"emissive_scalar({em['value']})")
            if any(f.startswith("emissive") for f in mat_data["flags"]):
                emissive_materials.append(mat_data["name"])

            # Valeurs potentiellement incohérentes
            rough = inps.get("roughness", {})
            if "connected_sources" not in rough and isinstance(rough.get("value"), (int, float)):
                if rough["value"] < 0.0 or rough["value"] > 1.0:
                    mat_data["inconsistencies"].append(f"roughness_hors_0_1({rough['value']})")
                elif rough["value"] == 0.0:
                    mat_data["inconsistencies"].append("roughness_exactement_0")
            met = inps.get("metallic", {})
            if "connected_sources" not in met and isinstance(met.get("value"), (int, float)):
                if met["value"] < 0.0 or met["value"] > 1.0:
                    mat_data["inconsistencies"].append(f"metallic_hors_0_1({met['value']})")
            cc = inps.get("clearcoat", {})
            if isinstance(cc.get("value"), (int, float)) and cc["value"] > 0.0 and "clearcoatRoughness" not in inps:
                mat_data["inconsistencies"].append("clearcoat_sans_clearcoatRoughness")

        for child in prim.GetAllChildren():
            if child.GetTypeName() == "Shader":
                sh = UsdShade.Shader(child)
                sh_id = str(sh.GetIdAttr().Get() or "")
                sh_entry: Dict[str, Any] = {"name": child.GetName(), "id": sh_id}
                file_inp = sh.GetInput("file")
                if file_inp and file_inp.Get():
                    tf = safe_value(file_inp.Get())
                    sh_entry["file"] = tf
                    referenced_textures.add(str(tf))
                    if str(tf) not in mat_data["textures_used"]:
                        mat_data["textures_used"].append(str(tf))
                mat_data["shaders"].append(sh_entry)

        if mat_data["inconsistencies"]:
            inconsistent_materials.append({"name": mat_data["name"], "issues": mat_data["inconsistencies"]})
        materials.append(mat_data)

    # Textures inutilisées (présentes dans le ZIP mais non référencées par aucun shader)
    norm_refs = {normalize_tex_ref(r) for r in referenced_textures}
    norm_ref_basenames = {Path(r).name.lower() for r in norm_refs}
    unused_textures = []
    for t in container_textures:
        tnorm = t.get("normalized_name") or normalize_tex_ref(t["name"])
        if tnorm not in norm_refs and Path(tnorm).name.lower() not in norm_ref_basenames:
            unused_textures.append(t["name"])

    summary = {
        "map_counts": dict(map_counts),
        "transparent_materials": transparent_materials,
        "emissive_materials": emissive_materials,
        "inconsistent_materials": inconsistent_materials,
        "unused_embedded_textures": unused_textures,
        "textures_1x1": [t["name"] for t in container_textures if t.get("is_1x1")],
    }
    return materials, sorted(referenced_textures), summary


def decompose_world_matrix(mat: Any) -> Dict[str, Any]:
    """Décompose une Gf.Matrix4d en translation et échelles d'axes (longueurs des lignes/colonnes)."""
    try:
        t = mat.ExtractTranslation()
        sx = mat.GetRow3(0).GetLength()
        sy = mat.GetRow3(1).GetLength()
        sz = mat.GetRow3(2).GetLength()
        return {
            "world_translation": round_list(t, 4),
            "world_scale_axes": [round(float(sx), 6), round(float(sy), 6), round(float(sz), 6)],
        }
    except Exception:
        return {"world_translation": None, "world_scale_axes": None}


def summarize_transform(prim: Any, xform_cache: Any) -> Dict[str, Any]:
    local_ops: List[Dict[str, Any]] = []
    if prim.IsA(UsdGeom.Xformable):
        xf = UsdGeom.Xformable(prim)
        for op in xf.GetOrderedXformOps():
            try:
                val = op.Get()
            except Exception:
                val = None
            local_ops.append(
                {
                    "op_name": op.GetOpName(),
                    "op_type": str(op.GetOpType()),
                    "value": safe_value(val),
                }
            )
    decomp: Dict[str, Any] = {"world_translation": None, "world_scale_axes": None}
    try:
        mat = xform_cache.GetLocalToWorldTransform(prim)
        decomp = decompose_world_matrix(mat)
    except Exception:
        pass
    return {
        "local_ops": local_ops,
        "world_translation": decomp["world_translation"],
        "world_scale_axes": decomp["world_scale_axes"],
    }


def compute_prim_bbox(prim: Any, bbox_cache: Any) -> Optional[Dict[str, Any]]:
    try:
        bbox = bbox_cache.ComputeWorldBound(prim)
        rng = bbox.ComputeAlignedRange()
        if rng.IsEmpty():
            return None
        bmin = rng.GetMin()
        bmax = rng.GetMax()
        size = rng.GetSize()
        mid = rng.GetMidpoint()
        return {
            "min": round_list(bmin, 4),
            "max": round_list(bmax, 4),
            "size": round_list(size, 4),
            "center": round_list(mid, 4),
        }
    except Exception:
        return None


def compute_union_bbox(bboxes: List[Dict[str, Any]]) -> Optional[Dict[str, Any]]:
    valid = [b for b in bboxes if b and b.get("min") and b.get("max")]
    if not valid:
        return None
    bmin = [min(b["min"][i] for b in valid) for i in range(3)]
    bmax = [max(b["max"][i] for b in valid) for i in range(3)]
    size = [round(bmax[i] - bmin[i], 4) for i in range(3)]
    center = [round((bmin[i] + bmax[i]) / 2.0, 4) for i in range(3)]
    return {
        "min": round_list(bmin, 4),
        "max": round_list(bmax, 4),
        "size": size,
        "center": center,
    }


def detect_parasitic_candidates(meshes: List[Dict[str, Any]], up_axis: str, meters_per_unit: float) -> List[Dict[str, Any]]:
    """Identifie les objets susceptibles de fausser la boîte englobante (jamais supprimés)."""
    candidates: List[Dict[str, Any]] = []
    up_idx = 1 if up_axis.upper() == "Y" else 2
    horiz_indices = [i for i in range(3) if i != up_idx]

    for m in meshes:
        reasons: List[str] = []
        name = m["name"]
        if any(rx.search(name) for rx in PARASITIC_NAME_PATTERNS):
            reasons.append("nom_suspect_plan_ou_decor")
        if m.get("face_count", 0) == 0:
            reasons.append("mesh_vide_0_face")
        bbox = m.get("bbox")
        if bbox and meters_per_unit:
            dims_m = [bbox["size"][i] * meters_per_unit for i in range(3)]
            h_max = max(dims_m[horiz_indices[0]], dims_m[horiz_indices[1]])
            v_size = dims_m[up_idx]
            if h_max > 1.5 and v_size < 0.02 and m.get("face_count", 0) <= 20:
                reasons.append("geometrie_plane_etendue_peu_de_faces")
        if reasons:
            candidates.append(
                {
                    "path": m["path"],
                    "name": name,
                    "faces": m.get("face_count", 0),
                    "bbox_size": bbox["size"] if bbox else None,
                    "reasons": reasons,
                }
            )
    return candidates


def classify_automotive_parts(prims_info: List[Dict[str, Any]]) -> Dict[str, Any]:
    results: Dict[str, Any] = {}
    candidate_prims = [p for p in prims_info if p["type"] in ("Mesh", "Xform", "Scope")]
    for category, rule in PART_RULES.items():
        inc = [re.compile(pat, re.IGNORECASE) for pat in rule["include"]]
        exc = [re.compile(pat, re.IGNORECASE) for pat in rule["exclude"]]
        matches = []
        for p in candidate_prims:
            name = p["name"]
            if any(rx.search(name) for rx in exc):
                continue
            if any(rx.search(name) for rx in inc):
                matches.append(
                    {
                        "path": p["path"],
                        "name": name,
                        "type": p["type"],
                        "child_count": p.get("child_count", 0),
                        "face_count": p.get("face_count"),
                        "est_triangles": p.get("est_triangles"),
                        "vertex_count": p.get("vertex_count"),
                        "bbox_size": p.get("bbox", {}).get("size") if p.get("bbox") else None,
                        "bbox_center": p.get("bbox", {}).get("center") if p.get("bbox") else None,
                        "world_translation": p.get("transform", {}).get("world_translation") if p.get("transform") else None,
                        "material": p.get("bound_material"),
                    }
                )
        mesh_matches = [m for m in matches if m["type"] == "Mesh"]
        xform_matches = [m for m in matches if m["type"] == "Xform"]
        if not matches:
            status = "non_detecte_par_nom"
            confidence = "incertaine"
        elif len(xform_matches) >= 2 and any(m["child_count"] > 0 for m in xform_matches):
            status = "elements_separes_candidats"
            confidence = "confirmée_par_structure"
        elif len(mesh_matches) >= 2:
            status = "elements_separes_candidats"
            confidence = "probable_par_nom"
        elif len(mesh_matches) == 1:
            status = "mesh_unique_a_verifier"
            confidence = "probable_par_nom"
        else:
            status = "groupe_ou_scope_seulement"
            confidence = "incertaine"
        results[category] = {
            "label": rule["label"],
            "status": status,
            "confidence": confidence,
            "match_count": len(matches),
            "mesh_match_count": len(mesh_matches),
            "xform_match_count": len(xform_matches),
            "matches": matches[:30],
            "truncated": len(matches) > 30,
        }
    return results


def analyze_orientation_clues(
    bbox_meters: Optional[List[float]],
    up_axis: str,
    automotive_parts: Dict[str, Any],
) -> Dict[str, Any]:
    clues: Dict[str, Any] = {
        "dominant_longitudinal_axis": None,
        "estimated_orientation_label": "indéterminée (validation visuelle requise)",
        "confidence": "faible",
        "evidence": [],
        "visually_confirmed": False,
    }
    if bbox_meters:
        up_idx = 1 if up_axis.upper() == "Y" else 2
        if up_idx == 1:
            span_x, span_z = bbox_meters[0], bbox_meters[2]
            if span_z > span_x * 1.15:
                clues["dominant_longitudinal_axis"] = "Z"
                clues["evidence"].append(f"Envergure horizontale : Z={span_z:.2f} m > X={span_x:.2f} m (axe longitudinal Z).")
            elif span_x > span_z * 1.15:
                clues["dominant_longitudinal_axis"] = "X"
                clues["evidence"].append(f"Envergure horizontale : X={span_x:.2f} m > Z={span_z:.2f} m (axe longitudinal X).")
            else:
                clues["dominant_longitudinal_axis"] = "indéterminé (proche carré)"
                clues["evidence"].append(f"Envergure horizontale presque carrée : X={span_x:.2f} m, Z={span_z:.2f} m.")

    # Indices feux avant / arrière
    hl_centers = [m["bbox_center"] for m in automotive_parts["headlights"]["matches"] if m.get("bbox_center")]
    tl_centers = [m["bbox_center"] for m in automotive_parts["taillights_brakes"]["matches"] if m.get("bbox_center")]
    dom = clues["dominant_longitudinal_axis"]
    if hl_centers and tl_centers and dom in ("X", "Z"):
        idx = 0 if dom == "X" else 2
        avg_hl = sum(c[idx] for c in hl_centers) / len(hl_centers)
        avg_tl = sum(c[idx] for c in tl_centers) / len(tl_centers)
        if avg_hl < avg_tl:
            sign = f"-{dom}"
        else:
            sign = f"+{dom}"
        clues["estimated_orientation_label"] = f"avant probable vers {sign} (indices feux)"
        clues["confidence"] = "moyenne"
        clues["evidence"].append(
            f"Centroïdes sur {dom} : phares={avg_hl:.3f}, feux arrière={avg_tl:.3f} (avant probable {sign})."
        )
    elif dom in ("X", "Z"):
        clues["estimated_orientation_label"] = f"axe longitudinal probable {dom} (sens +/- non prouvé)"
        clues["confidence"] = "faible"

    # Indices roues
    wh_centers = [m["bbox_center"] for m in automotive_parts["wheels"]["matches"] if m.get("bbox_center")]
    if wh_centers:
        clues["evidence"].append(f"{len(wh_centers)} centroïde(s) de candidats 'roues' disponibles dans le JSON.")
    else:
        clues["evidence"].append("Aucun centroïde de roue identifiable par nom.")

    return clues


def evaluate_dimension_confidence(dims_m: Optional[List[float]], up_axis: str, has_parasites: bool) -> Dict[str, Any]:
    if not dims_m:
        return {"level": "indéterminée", "reason": "Boîte englobante non calculable."}
    up_idx = 1 if up_axis.upper() == "Y" else 2
    horiz = [dims_m[i] for i in range(3) if i != up_idx]
    length = max(horiz)
    width = min(horiz)
    height = dims_m[up_idx]
    plausible = (2.5 <= length <= 6.5) and (1.2 <= width <= 2.8) and (0.6 <= height <= 2.4)
    if plausible and not has_parasites:
        return {
            "level": "élevé",
            "reason": f"Dimensions plausibles pour un véhicule ({length:.2f}×{width:.2f}×{height:.2f} m), aucun parasite détecté.",
        }
    if plausible and has_parasites:
        return {
            "level": "moyen",
            "reason": f"Dimensions plausibles ({length:.2f}×{width:.2f}×{height:.2f} m), mais objets parasites candidats présents.",
        }
    return {
        "level": "faible",
        "reason": f"Dimensions hors plage automobile usuelle ({length:.2f}×{width:.2f}×{height:.2f} m) — validation manuelle requise.",
    }


def inspect_stage_pxr(usdz_path: Path, container_info: Dict[str, Any]) -> Dict[str, Any]:
    stage = Usd.Stage.Open(str(usdz_path))
    if stage is None:
        raise RuntimeError(f"Impossible d'ouvrir le stage OpenUSD : {usdz_path}")

    up_axis = str(UsdGeom.GetStageUpAxis(stage))
    meters_per_unit = float(UsdGeom.GetStageMetersPerUnit(stage))
    up_axis_authored = bool(stage.HasAuthoredMetadata(UsdGeom.Tokens.upAxis))
    mpu_authored = bool(stage.HasAuthoredMetadata(UsdGeom.Tokens.metersPerUnit))
    default_prim = stage.GetDefaultPrim()
    time_code = Usd.TimeCode.Default()

    bbox_cache = UsdGeom.BBoxCache(
        time_code,
        includedPurposes=[UsdGeom.Tokens.default_, UsdGeom.Tokens.render],
    )
    xform_cache = UsdGeom.XformCache(time_code)

    type_counts: Counter[str] = Counter()
    hierarchy: List[Dict[str, Any]] = []
    meshes: List[Dict[str, Any]] = []
    top_level_transforms: List[Dict[str, Any]] = []
    total_vertices = 0
    total_faces = 0
    total_est_triangles = 0
    arity_counts = {"triangles": 0, "quads": 0, "ngons": 0}
    max_depth = 0
    has_normals_count = 0
    has_uvs_count = 0
    has_display_color_count = 0
    subdiv_schemes: Counter[str] = Counter()

    for prim in stage.Traverse():
        path_str = str(prim.GetPath())
        type_name = prim.GetTypeName() or "Untyped"
        depth = path_str.count("/") - 1
        max_depth = max(max_depth, depth)
        type_counts[type_name] += 1

        entry: Dict[str, Any] = {
            "path": path_str,
            "name": prim.GetName(),
            "type": type_name,
            "depth": depth,
            "child_count": len(prim.GetChildren()),
        }

        if type_name in ("Xform", "Mesh"):
            tr = summarize_transform(prim, xform_cache)
            entry["transform"] = tr
            bbox = compute_prim_bbox(prim, bbox_cache)
            if bbox:
                entry["bbox"] = bbox
            if depth <= 3 and tr["local_ops"]:
                top_level_transforms.append(
                    {
                        "path": path_str,
                        "type": type_name,
                        "depth": depth,
                        "local_ops": tr["local_ops"],
                        "world_scale_axes": tr["world_scale_axes"],
                        "world_translation": tr["world_translation"],
                    }
                )

        if prim.IsA(UsdGeom.Mesh):
            mesh = UsdGeom.Mesh(prim)
            points = mesh.GetPointsAttr().Get()
            face_counts = mesh.GetFaceVertexCountsAttr().Get()
            v_count = len(points) if points is not None else 0
            f_count = len(face_counts) if face_counts is not None else 0

            # Estimation exacte du nombre de triangles par triangulation en éventail
            est_tris = 0
            if face_counts is not None:
                for c in face_counts:
                    ci = int(c)
                    if ci == 3:
                        arity_counts["triangles"] += 1
                    elif ci == 4:
                        arity_counts["quads"] += 1
                    elif ci > 4:
                        arity_counts["ngons"] += 1
                    if ci >= 3:
                        est_tris += ci - 2

            total_vertices += v_count
            total_faces += f_count
            total_est_triangles += est_tris

            normals_attr = mesh.GetNormalsAttr()
            has_normals = bool(normals_attr and normals_attr.HasAuthoredValue())
            if has_normals:
                has_normals_count += 1

            primvars_api = UsdGeom.PrimvarsAPI(mesh)
            uv_names = [
                pv.GetPrimvarName()
                for pv in primvars_api.GetPrimvars()
                if pv.GetPrimvarName().lower() in ("st", "uv", "uvmap", "texcoord", "st0", "st1")
                or str(pv.GetTypeName()).lower().startswith("texcoord")
            ]
            has_uvs = len(uv_names) > 0
            if has_uvs:
                has_uvs_count += 1

            disp_color = mesh.GetDisplayColorAttr()
            if disp_color and disp_color.HasAuthoredValue():
                has_display_color_count += 1

            subdiv = mesh.GetSubdivisionSchemeAttr().Get()
            if subdiv is not None:
                subdiv_schemes[str(subdiv)] += 1

            bound_mat = None
            binding_api = UsdShade.MaterialBindingAPI(prim)
            mat, _ = binding_api.ComputeBoundMaterial()
            if mat:
                bound_mat = str(mat.GetPath())

            entry["vertex_count"] = v_count
            entry["face_count"] = f_count
            entry["est_triangles"] = est_tris
            entry["has_normals"] = has_normals
            entry["uv_primvars"] = uv_names
            entry["bound_material"] = bound_mat
            meshes.append(entry)

        hierarchy.append(entry)

    # 3 boîtes englobantes comparées (en unités de scène après transformations monde)
    stage_bbox_target = default_prim if default_prim and default_prim.IsValid() else stage.GetPseudoRoot()
    bbox_complete = compute_prim_bbox(stage_bbox_target, bbox_cache)
    bbox_meshes_only = compute_union_bbox([m["bbox"] for m in meshes if m.get("bbox")])

    parasitic_candidates = detect_parasitic_candidates(meshes, up_axis, meters_per_unit)
    parasitic_paths = {p["path"] for p in parasitic_candidates}
    bbox_filtered = compute_union_bbox(
        [m["bbox"] for m in meshes if m.get("bbox") and m["path"] not in parasitic_paths]
    )

    # Dimensions physiques en mètres (base : bbox_filtered si disponible, sinon complete)
    def to_meters(bb: Optional[Dict[str, Any]]) -> Optional[List[float]]:
        if not bb:
            return None
        return [round(bb["size"][i] * meters_per_unit, 4) for i in range(3)]

    axis_idx = 1 if up_axis.upper() == "Y" else 2
    dims_complete_m = to_meters(bbox_complete)
    dims_meshes_m = to_meters(bbox_meshes_only)
    dims_filtered_m = to_meters(bbox_filtered)
    ground_offset_complete_m = round(bbox_complete["min"][axis_idx] * meters_per_unit, 4) if bbox_complete else None
    ground_offset_filtered_m = round(bbox_filtered["min"][axis_idx] * meters_per_unit, 4) if bbox_filtered else None

    materials, referenced_textures, mat_summary = inspect_materials(stage, container_info["textures"])
    automotive_parts = classify_automotive_parts(hierarchy)
    orientation_clues = analyze_orientation_clues(dims_filtered_m or dims_complete_m, up_axis, automotive_parts)
    dim_confidence = evaluate_dimension_confidence(
        dims_filtered_m or dims_complete_m, up_axis, bool(parasitic_candidates)
    )

    # Classification des anomalies (confirmées vs probables vs à vérifier visuellement)
    confirmed_anomalies: List[str] = []
    probable_anomalies: List[str] = []
    visual_checks: List[str] = [
        "Confirmer visuellement l'orientation avant réelle du véhicule (cible AUTODROME : -Z avant, +Y haut, +X droite).",
        "Contrôler les reflets peinture/clearcoat, les vitres, le carbone et les normales sous éclairage SceneKit/IBL.",
        "Valider les pivots exacts des moyeux (rotation roue + braquage avant) et des étriers fixes.",
    ]

    if up_axis.upper() != "Y":
        confirmed_anomalies.append(f"upAxis={up_axis} (cible AUTODROME : Y).")
    if abs(meters_per_unit - 1.0) > 1e-4:
        confirmed_anomalies.append(
            f"metersPerUnit={meters_per_unit} ({'explicite' if mpu_authored else 'valeur par défaut'}) — cible : 1.0."
        )
    if ground_offset_filtered_m is not None and abs(ground_offset_filtered_m) > 0.02:
        confirmed_anomalies.append(
            f"Bas de géométrie (hors parasites) décalé du sol : {ground_offset_filtered_m:+.4f} m (cible : 0.0 m)."
        )
    if bbox_filtered:
        cx, _, cz = bbox_filtered["center"]
        cx_m, cz_m = cx * meters_per_unit, cz * meters_per_unit
        if abs(cx_m) > 0.08 or abs(cz_m) > 0.08:
            confirmed_anomalies.append(
                f"Centre horizontal (hors parasites) décalé : X={cx_m:+.3f} m, Z={cz_m:+.3f} m."
            )
    if type_counts.get("Mesh", 0) == 1:
        confirmed_anomalies.append("Un seul Mesh dans toute la scène (géométrie entièrement fusionnée).")
    if total_est_triangles > 500_000:
        confirmed_anomalies.append(
            f"Charge géométrique élevée : ~{total_est_triangles:,} triangles estimés ({total_faces:,} faces USD)."
        )
    if has_uvs_count == 0 and len(meshes) > 0:
        confirmed_anomalies.append("Aucune UV détectée sur l'ensemble des meshes.")
    if mat_summary["textures_1x1"]:
        confirmed_anomalies.append(f"{len(mat_summary['textures_1x1'])} texture(s) 1×1 détectée(s).")
    if mat_summary["unused_embedded_textures"]:
        probable_anomalies.append(
            f"{len(mat_summary['unused_embedded_textures'])} texture(s) embarquée(s) non référencée(s) par aucun shader."
        )
    if parasitic_candidates:
        probable_anomalies.append(
            f"{len(parasitic_candidates)} objet(s) parasite(s) ou plan(s) candidat(s) détecté(s)."
        )
    if mat_summary["inconsistent_materials"]:
        probable_anomalies.append(
            f"{len(mat_summary['inconsistent_materials'])} matériau(x) avec valeurs/colorSpace potentiellement incohérents."
        )
    if automotive_parts["wheels"]["status"] == "non_detecte_par_nom":
        visual_checks.append(
            "Aucune roue identifiable par nom : vérifier visuellement si les roues sont regroupées ou nommées autrement."
        )
    if automotive_parts["lights_generic"]["match_count"] > 0:
        visual_checks.append(
            "Des éclairages ont un nom générique ('lights'/'lamps') : distinguer phares avant et feux arrière visuellement."
        )

    return {
        "stage": {
            "up_axis": up_axis,
            "up_axis_authored": up_axis_authored,
            "meters_per_unit": meters_per_unit,
            "meters_per_unit_authored": mpu_authored,
            "default_prim": str(default_prim.GetPath()) if default_prim and default_prim.IsValid() else None,
            "has_time_samples": stage.HasAuthoredTimeCodeRange(),
        },
        "calculation_method": {
            "bbox_space": "world_space",
            "api": "UsdGeom.BBoxCache.ComputeWorldBound + ComputeAlignedRange (toutes transformations parentes appliquées une seule fois par OpenUSD)",
            "unit_conversion": "dimensions_meters = world_bbox_size * metersPerUnit",
            "triangle_estimation": "exact_for_convex_fan_triangulation: sum(max(0, faceVertexCount - 2))",
        },
        "counts": {
            "total_prims": len(hierarchy),
            "max_depth": max_depth,
            "meshes": type_counts.get("Mesh", 0),
            "xforms": type_counts.get("Xform", 0),
            "scopes": type_counts.get("Scope", 0),
            "materials": len(materials),
            "shaders": type_counts.get("Shader", 0),
            "referenced_textures": len(referenced_textures),
            "total_vertices": total_vertices,
            "total_faces_exact": total_faces,
            "total_triangles_estimated": total_est_triangles,
            "face_arity": arity_counts,
            "meshes_with_normals": has_normals_count,
            "meshes_with_uvs": has_uvs_count,
            "meshes_with_display_color": has_display_color_count,
            "prim_types": dict(type_counts.most_common()),
            "subdivision_schemes": dict(subdiv_schemes),
        },
        "geometry": {
            "bbox_complete_world_stage_units": bbox_complete,
            "bbox_meshes_only_world_stage_units": bbox_meshes_only,
            "bbox_filtered_no_parasites_world_stage_units": bbox_filtered,
            "dimensions_complete_meters": dims_complete_m,
            "dimensions_meshes_only_meters": dims_meshes_m,
            "dimensions_filtered_meters": dims_filtered_m,
            "ground_offset_complete_meters": ground_offset_complete_m,
            "ground_offset_filtered_meters": ground_offset_filtered_m,
            "dimension_confidence": dim_confidence,
            "parasitic_candidates": parasitic_candidates,
            "top_level_transforms": top_level_transforms[:40],
            "top_meshes_by_triangles": sorted(
                [
                    {
                        "path": m["path"],
                        "name": m["name"],
                        "vertices": m["vertex_count"],
                        "faces": m["face_count"],
                        "est_triangles": m["est_triangles"],
                        "bbox_size": m.get("bbox", {}).get("size"),
                        "material": m.get("bound_material"),
                        "has_normals": m.get("has_normals"),
                        "uv_primvars": m.get("uv_primvars"),
                    }
                    for m in meshes
                ],
                key=lambda x: -x["est_triangles"],
            )[:30],
        },
        "orientation_clues": orientation_clues,
        "automotive_parts": automotive_parts,
        "materials": materials,
        "materials_summary": mat_summary,
        "referenced_textures": referenced_textures,
        "hierarchy": hierarchy,
        "confirmed_anomalies": confirmed_anomalies,
        "probable_anomalies": probable_anomalies,
        "visual_checks_required": visual_checks,
        "limitations": [
            "Aucun rendu 3D réel n'est effectué : les matériaux, normales visuelles et sens avant/arrière restent à confirmer visuellement.",
            "La détection de pièces repose sur les noms et la structure de la hiérarchie ; une géométrie fusionnée ou mal nommée peut contenir des roues sans être listée.",
            "Le nombre de triangles est une estimation exacte pour triangulation en éventail des polygones convexes.",
        ],
    }


def render_markdown_report(report: Dict[str, Any]) -> str:
    lines: List[str] = []
    lines.append("# AUTODROME — Audit technique fiabilisé des modèles USDZ (v2)")
    lines.append("")
    lines.append(f"- Date (UTC) : `{report['generated_at_utc']}`")
    lines.append(f"- Mode d'exécution : `{report['mode']}`")
    lines.append(f"- OpenUSD (`pxr`) : `{report['pxr_version'] or 'INDISPONIBLE'}`")
    lines.append(f"- Pillow : `{'Disponible' if report['has_pil'] else 'Absent'}`")
    lines.append(f"- Modèles ciblés : **{len(report['models'])}** (3 actifs CC BY 4.0 + 2 supplémentaires CC BY 4.0)")
    lines.append(f"- Modèles CC BY-NC exclus : {', '.join(f'`{m}`' for m in EXCLUDED_NC_MODELS)}")
    lines.append(f"- Convention cible : racine `{AUTODROME_TARGET_CONVENTION['root_name']}`, `1 u = 1 m`, `{AUTODROME_TARGET_CONVENTION['up_axis']}` haut, `{AUTODROME_TARGET_CONVENTION['forward_axis']}` avant, `{AUTODROME_TARGET_CONVENTION['right_axis']}` droite.")
    lines.append("")

    # Tableau comparatif
    lines.append("## Comparatif synthétique")
    lines.append("")
    if report["mode"] == "openusd_full":
        lines.append("| Véhicule | Statut | Taille | Meshes | Faces | ~Triangles | Dim. filtrées (m) | Conf. dim. | Orient. probable | Sol (m) |")
        lines.append("| --- | --- | ---: | ---: | ---: | ---: | --- | --- | --- | ---: |")
        for m in report["models"]:
            if m.get("error"):
                lines.append(f"| {m['label']} | `{m['status']}` | — | ERREUR | — | — | — | — | — | `{m['error']}` |")
                continue
            c = m["container"]
            o = m["openusd"]
            dims = o["geometry"]["dimensions_filtered_meters"] or o["geometry"]["dimensions_complete_meters"]
            dims_str = f"{dims[0]:.2f}×{dims[1]:.2f}×{dims[2]:.2f}" if dims else "n/d"
            sol = o["geometry"]["ground_offset_filtered_meters"]
            sol_str = f"{sol:+.3f}" if sol is not None else "n/d"
            lines.append(
                f"| {m['label']} | `{m['status']}` | {c['file_size_human']} | "
                f"{o['counts']['meshes']} | {o['counts']['total_faces_exact']:,} | "
                f"~{o['counts']['total_triangles_estimated']:,} | {dims_str} | "
                f"{o['geometry']['dimension_confidence']['level']} | "
                f"{o['orientation_clues']['estimated_orientation_label']} | {sol_str} |"
            )
    else:
        lines.append("| Véhicule | Statut | Taille | Couche USD | Taille USD | Textures | 1×1 | Poids textures |")
        lines.append("| --- | --- | ---: | --- | ---: | ---: | ---: | ---: |")
        for m in report["models"]:
            if m.get("error"):
                lines.append(f"| {m['label']} | `{m['status']}` | — | ERREUR | — | — | — | `{m['error']}` |")
                continue
            c = m["container"]
            usd_fmt = c["usd_layers"][0]["format"] if c["usd_layers"] else "?"
            usd_size = c["usd_layers"][0]["size_human"] if c["usd_layers"] else "?"
            lines.append(
                f"| {m['label']} | `{m['status']}` | {c['file_size_human']} | {usd_fmt} | "
                f"{usd_size} | {c['texture_count']} | {len(c['textures_1x1'])} | {fmt_bytes(c['texture_total_bytes'])} |"
            )
    lines.append("")

    # Fiches détaillées
    for m in report["models"]:
        lines.append(f"## {m['label']}")
        lines.append("")
        lines.append(f"- Fichier : `{m['path']}` | Statut : `{m['status']}` | Licence : **{m['license']}**")
        if m.get("error"):
            lines.append(f"- **Erreur d'analyse** : `{m['error']}`")
            lines.append("")
            continue

        c = m["container"]
        lines.append(f"- Conteneur : **{c['file_size_human']}** ({c['zip_entry_count']} entrées), textures : **{c['texture_count']}** ({fmt_bytes(c['texture_total_bytes'])}), textures 1×1 : **{len(c['textures_1x1'])}**")
        if c["container_warnings"]:
            for w in c["container_warnings"]:
                lines.append(f"- ⚠️ Conteneur : {w}")

        if m.get("openusd"):
            o = m["openusd"]
            st = o["stage"]
            geo = o["geometry"]
            cnt = o["counts"]
            ms = o["materials_summary"]

            lines.append("")
            lines.append("### Unités, transformations et boîtes englobantes")
            lines.append("")
            lines.append(f"- `upAxis` : `{st['up_axis']}` ({'explicite' if st['up_axis_authored'] else 'défaut'}) | `metersPerUnit` : `{st['meters_per_unit']}` ({'explicite' if st['meters_per_unit_authored'] else 'défaut'})")
            lines.append(f"- Méthode : `{o['calculation_method']['api']}`")
            lines.append(f"- Dimensions complète (m) : `{geo['dimensions_complete_meters']}` | meshes seuls (m) : `{geo['dimensions_meshes_only_meters']}` | hors parasites (m) : `{geo['dimensions_filtered_meters']}`")
            lines.append(f"- Confiance dimensions : **{geo['dimension_confidence']['level']}** — {geo['dimension_confidence']['reason']}")
            if geo["top_level_transforms"]:
                lines.append("- Transformations principales (profondeur ≤ 3) :")
                for tr in geo["top_level_transforms"][:10]:
                    ops_s = ", ".join(f"{op['op_name']}={op['value']}" for op in tr["local_ops"][:3])
                    lines.append(f"  - `{tr['path']}` ({tr['type']}) : `{ops_s}` | échelle monde `{tr['world_scale_axes']}`")
            if geo["parasitic_candidates"]:
                lines.append("- Objets parasites candidats (non supprimés) :")
                for pc in geo["parasitic_candidates"][:10]:
                    lines.append(f"  - `{pc['path']}` ({pc['faces']} faces) — {', '.join(pc['reasons'])}")

            lines.append("")
            lines.append("### Indices d'orientation")
            lines.append("")
            ori = o["orientation_clues"]
            lines.append(f"- Estimation : **{ori['estimated_orientation_label']}** (confiance : `{ori['confidence']}`, confirmée visuellement : `non`)")
            for ev in ori["evidence"]:
                lines.append(f"  - {ev}")

            lines.append("")
            lines.append("### Performance (mesures exactes vs estimations)")
            lines.append("")
            fa = cnt["face_arity"]
            lines.append(
                f"- Exact : **{cnt['meshes']}** meshes, **{cnt['total_vertices']:,}** sommets, "
                f"**{cnt['total_faces_exact']:,}** faces USD (tri={fa['triangles']:,}, quad={fa['quads']:,}, ngon={fa['ngons']:,}), "
                f"**{cnt['materials']}** matériaux, **{c['texture_count']}** textures embarquées (**{cnt['referenced_textures']}** réf.)."
            )
            lines.append(f"- Estimé : **~{cnt['total_triangles_estimated']:,}** triangles après triangulation.")

            lines.append("")
            lines.append("### Éléments automobiles (anti-faux-positifs)")
            lines.append("")
            lines.append("| Catégorie | Statut | Confiance | Mesh | Xform | Exemples |")
            lines.append("| --- | --- | --- | ---: | ---: | --- |")
            for cat in o["automotive_parts"].values():
                ex = ", ".join(f"`{x['name']}`" for x in cat["matches"][:4]) or "—"
                if cat["match_count"] > 4:
                    ex += f" (+{cat['match_count'] - 4})"
                lines.append(f"| {cat['label']} | `{cat['status']}` | `{cat['confidence']}` | {cat['mesh_match_count']} | {cat['xform_match_count']} | {ex} |")

            lines.append("")
            lines.append("### Matériaux et textures")
            lines.append("")
            lines.append(f"- Maps connectées : `{ms['map_counts']}`")
            lines.append(f"- Matériaux transparents : **{len(ms['transparent_materials'])}** | émissifs : **{len(ms['emissive_materials'])}** | incohérences potentielles : **{len(ms['inconsistent_materials'])}**")
            lines.append(f"- Textures embarquées inutilisées : **{len(ms['unused_embedded_textures'])}** | textures 1×1 : **{len(ms['textures_1x1'])}**")

            lines.append("")
            lines.append("### Synthèse des anomalies et vérifications")
            lines.append("")
            lines.append("- **Anomalies confirmées** : " + (" ; ".join(o["confirmed_anomalies"]) if o["confirmed_anomalies"] else "aucune."))
            lines.append("- **Anomalies probables** : " + (" ; ".join(o["probable_anomalies"]) if o["probable_anomalies"] else "aucune."))
            lines.append("- **À vérifier visuellement** : " + " ; ".join(o["visual_checks_required"]))
            lines.append("- **Limitations** : " + " ; ".join(o["limitations"]))
        else:
            lines.append("")
            lines.append("*Inspection OpenUSD non exécutée (mode `--container-only`).*")
        lines.append("")

    return "\n".join(lines).rstrip() + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description="Audit technique fiabilisé (v2) des modèles USDZ d'AUTODROME.")
    parser.add_argument("--repo-root", default=".", help="Racine du dépôt AUTODROME (défaut : .).")
    parser.add_argument("--output-dir", default="audit_output", help="Dossier de sortie.")
    parser.add_argument("--container-only", action="store_true", help="Inspecter uniquement les conteneurs ZIP/USDZ.")
    args = parser.parse_args()

    if not args.container_only and not HAS_PXR:
        print("ERREUR : Le module OpenUSD (`pxr`) n'est pas disponible.", file=sys.stderr)
        if PXR_IMPORT_ERROR:
            print(f"Détail : {PXR_IMPORT_ERROR}", file=sys.stderr)
        return 2

    repo_root = Path(args.repo_root).resolve()
    out_dir = Path(args.output_dir).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    pxr_version = None
    if HAS_PXR:
        try:
            ver = Usd.GetVersion()
            pxr_version = f"{ver[0]}.{ver[1]}.{ver[2]}"
        except Exception:
            pxr_version = "importé (version inconnue)"

    report: Dict[str, Any] = {
        "schema_version": 2,
        "generated_at_utc": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
        "mode": "container_only" if args.container_only else "openusd_full",
        "pxr_version": pxr_version,
        "has_pil": HAS_PIL,
        "target_convention": AUTODROME_TARGET_CONVENTION,
        "excluded_non_commercial_models": EXCLUDED_NC_MODELS,
        "models": [],
        "failed_models_count": 0,
    }

    failures = 0
    for spec in TARGET_MODELS:
        model_path = repo_root / spec["path"]
        entry: Dict[str, Any] = dict(spec)
        if not model_path.is_file():
            entry["error"] = f"Fichier introuvable : {spec['path']}"
            failures += 1
            report["models"].append(entry)
            continue

        entry["container"] = inspect_container(model_path)
        if not args.container_only:
            try:
                entry["openusd"] = inspect_stage_pxr(model_path, entry["container"])
            except Exception as exc:
                entry["error"] = f"Échec analyse OpenUSD : {type(exc).__name__}: {exc}"
                failures += 1
        report["models"].append(entry)

    report["failed_models_count"] = failures
    json_path = out_dir / "AUDIT_USDZ.json"
    md_path = out_dir / "AUDIT_USDZ.md"
    json_path.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    md_path.write_text(render_markdown_report(report), encoding="utf-8")

    print(f"Audit terminé ({report['mode']}) — échecs : {failures}/{len(TARGET_MODELS)}.")
    print(f"- Markdown : {md_path}")
    print(f"- JSON     : {json_path}")
    return 1 if failures > 0 else 0


if __name__ == "__main__":
    raise SystemExit(main())
