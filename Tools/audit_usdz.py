#!/usr/bin/env python3
"""
AUTODROME — Audit technique automatisé des modèles USDZ.

Analyse les 3 modèles actifs (CC BY 4.0) et les 2 modèles supplémentaires
compatibles (CC BY 4.0) à l'aide d'OpenUSD (`pxr`) sans jamais modifier les
fichiers USDZ originaux.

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
import os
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

# Règles de détection par nom de prim (uniquement sur des prims réels dans la hiérarchie).
PART_PATTERNS: Dict[str, List[str]] = {
    "wheels": [r"\bwheel\b", r"wheel_", r"_wheel", r"wheelf", r"wheelr", r"roue", r"wheel_fl", r"wheel_fr", r"wheel_rl", r"wheel_rr"],
    "tires": [r"\btire\b", r"\btyre\b", r"tire_", r"tyre_", r"pneu", r"sidewall", r"tread"],
    "rims": [r"\brim\b", r"rim_", r"jante", r"spoke", r"alloy"],
    "brake_discs": [r"\bdisc\b", r"\bdisk\b", r"\brotor\b", r"brake_disc", r"brakedisc"],
    "calipers": [r"caliper", r"étrier", r"etrier", r"brake_caliper"],
    "doors": [r"\bdoor\b", r"door_", r"_door", r"porte"],
    "hood": [r"\bhood\b", r"bonnet", r"capot"],
    "trunk": [r"\btrunk\b", r"\bboot\b", r"coffre", r"tailgate", r"engine_cover"],
    "canopy_cockpit": [r"canopy", r"cockpit", r"hatch"],
    "glass_windows": [r"glass", r"window", r"windshield", r"windscreen", r"vitre", r"visor"],
    "headlights": [r"headlight", r"head_light", r"headlamp", r"front_light", r"drl", r"phare"],
    "taillights_brakes": [r"taillight", r"tail_light", r"rear_light", r"brake_light", r"brakelight", r"stoplight"],
    "steering_wheel": [r"steering", r"\bsteer\b", r"volant"],
    "seats": [r"\bseat\b", r"seats", r"siège", r"siege", r"bucket"],
    "interior": [r"interior", r"cabin", r"dash", r"console", r"gauge", r"carpet", r"habitacle"],
    "engine_mechanical": [r"engine", r"motor", r"exhaust", r"muffler", r"intake", r"turbo", r"suspension", r"coil", r"spring", r"chassis", r"radiator"],
    "body_paint_carbon_trim": [r"\bbody\b", r"paint", r"carbon", r"aero", r"wing", r"spoiler", r"diffuser", r"splitter", r"bumper", r"fender", r"skirt", r"trim", r"badge", r"logo", r"mirror"],
}

PART_LABELS_FR: Dict[str, str] = {
    "wheels": "Roues",
    "tires": "Pneus",
    "rims": "Jantes",
    "brake_discs": "Disques de frein",
    "calipers": "Étriers de frein",
    "doors": "Portes",
    "hood": "Capot",
    "trunk": "Coffre / capot moteur",
    "canopy_cockpit": "Canopy / cockpit",
    "glass_windows": "Vitres / pare-brise",
    "headlights": "Phares",
    "taillights_brakes": "Feux arrière / stop",
    "steering_wheel": "Volant",
    "seats": "Sièges",
    "interior": "Habitacle",
    "engine_mechanical": "Moteur / mécanique",
    "body_paint_carbon_trim": "Carrosserie / aéro / finition",
}

USD_EXTENSIONS = (".usd", ".usda", ".usdc")
IMAGE_EXTENSIONS = (".png", ".jpg", ".jpeg", ".webp", ".tga", ".bmp", ".exr", ".hdr")


def fmt_bytes(num_bytes: int) -> str:
    value = float(num_bytes)
    for unit in ("o", "Ko", "Mo", "Go"):
        if value < 1024.0 or unit == "Go":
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


def inspect_container(usdz_path: Path) -> Dict[str, Any]:
    info: Dict[str, Any] = {
        "file_size_bytes": usdz_path.stat().st_size,
        "file_size_human": fmt_bytes(usdz_path.stat().st_size),
        "zip_entry_count": 0,
        "usd_layers": [],
        "textures": [],
        "texture_count": 0,
        "texture_total_bytes": 0,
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
                        "ext": Path(entry.filename).suffix.lower(),
                        "size_bytes": entry.file_size,
                        "size_human": fmt_bytes(entry.file_size),
                        "width": None,
                        "height": None,
                        "mode": None,
                    }
                    if HAS_PIL:
                        try:
                            data = zf.read(entry)
                            with Image.open(io.BytesIO(data)) as img:
                                tex_entry["width"] = img.width
                                tex_entry["height"] = img.height
                                tex_entry["mode"] = img.mode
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
                "source_id": str(src_shader.GetIdAttr().Get()) if src_shader and src_shader.GetIdAttr() and src_shader.GetIdAttr().Get() is not None else None,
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


def inspect_materials(stage: Any) -> Tuple[List[Dict[str, Any]], List[str]]:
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
                    for link in val.get("connected_sources", []):
                        tex = link.get("texture_file")
                        if tex:
                            referenced_textures.add(str(tex))
                            if str(tex) not in mat_data["textures_used"]:
                                mat_data["textures_used"].append(str(tex))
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
        materials.append(mat_data)
    return materials, sorted(referenced_textures)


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
    world_translation = None
    try:
        mat = xform_cache.GetLocalToWorldTransform(prim)
        t = mat.ExtractTranslation()
        world_translation = round_list(t, 4)
    except Exception:
        pass
    return {
        "local_ops": local_ops,
        "world_translation": world_translation,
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


def classify_automotive_parts(prims_info: List[Dict[str, Any]]) -> Dict[str, Any]:
    results: Dict[str, Any] = {}
    candidate_prims = [
        p for p in prims_info if p["type"] in ("Mesh", "Xform", "Scope")
    ]
    for category, patterns in PART_PATTERNS.items():
        compiled = [re.compile(pat, re.IGNORECASE) for pat in patterns]
        matches = []
        for p in candidate_prims:
            name = p["name"]
            if any(rx.search(name) for rx in compiled):
                matches.append(
                    {
                        "path": p["path"],
                        "name": name,
                        "type": p["type"],
                        "face_count": p.get("face_count"),
                        "vertex_count": p.get("vertex_count"),
                        "bbox_size": p.get("bbox", {}).get("size") if p.get("bbox") else None,
                        "bbox_center": p.get("bbox", {}).get("center") if p.get("bbox") else None,
                        "material": p.get("bound_material"),
                    }
                )
        mesh_matches = [m for m in matches if m["type"] == "Mesh"]
        xform_matches = [m for m in matches if m["type"] == "Xform"]
        if not matches:
            status = "non_detecte_par_nom"
        elif len(mesh_matches) == 1 and not xform_matches:
            status = "mesh_unique_a_verifier"
        elif len(mesh_matches) >= 2 or len(xform_matches) >= 1:
            status = "elements_separes_candidats"
        else:
            status = "groupe_ou_scope_seulement"
        results[category] = {
            "label": PART_LABELS_FR[category],
            "status": status,
            "match_count": len(matches),
            "mesh_match_count": len(mesh_matches),
            "xform_match_count": len(xform_matches),
            "matches": matches[:25],
            "truncated": len(matches) > 25,
        }
    return results


def inspect_stage_pxr(usdz_path: Path) -> Dict[str, Any]:
    stage = Usd.Stage.Open(str(usdz_path))
    if stage is None:
        raise RuntimeError(f"Impossible d'ouvrir le stage OpenUSD : {usdz_path}")

    up_axis = str(UsdGeom.GetStageUpAxis(stage))
    meters_per_unit = UsdGeom.GetStageMetersPerUnit(stage)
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
    total_vertices = 0
    total_faces = 0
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
            entry["transform"] = summarize_transform(prim, xform_cache)
            bbox = compute_prim_bbox(prim, bbox_cache)
            if bbox:
                entry["bbox"] = bbox

        if prim.IsA(UsdGeom.Mesh):
            mesh = UsdGeom.Mesh(prim)
            points = mesh.GetPointsAttr().Get()
            face_counts = mesh.GetFaceVertexCountsAttr().Get()
            v_count = len(points) if points is not None else 0
            f_count = len(face_counts) if face_counts is not None else 0
            total_vertices += v_count
            total_faces += f_count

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
            entry["has_normals"] = has_normals
            entry["uv_primvars"] = uv_names
            entry["bound_material"] = bound_mat

            meshes.append(entry)

        hierarchy.append(entry)

    # Boîte englobante globale
    stage_bbox_target = default_prim if default_prim and default_prim.IsValid() else stage.GetPseudoRoot()
    global_bbox = compute_prim_bbox(stage_bbox_target, bbox_cache)

    # Conversion indicative en mètres si metersPerUnit est défini
    dimensions_meters = None
    ground_offset_y_meters = None
    if global_bbox and meters_per_unit:
        sx, sy, sz = global_bbox["size"]
        dimensions_meters = [round(sx * meters_per_unit, 4), round(sy * meters_per_unit, 4), round(sz * meters_per_unit, 4)]
        axis_idx = 1 if up_axis.upper() == "Y" else 2
        ground_offset_y_meters = round(global_bbox["min"][axis_idx] * meters_per_unit, 4)

    materials, referenced_textures = inspect_materials(stage)
    automotive_parts = classify_automotive_parts(hierarchy)

    # Détection d'anomalies factuelles
    issues: List[str] = []
    if up_axis.upper() != "Y":
        issues.append(f"Axe vertical non standard pour SceneKit : upAxis={up_axis} (attendu : Y).")
    if meters_per_unit and abs(meters_per_unit - 1.0) > 1e-4:
        issues.append(f"Échelle stage différente de 1 m/unité : metersPerUnit={meters_per_unit}.")
    if ground_offset_y_meters is not None and abs(ground_offset_y_meters) > 0.02:
        issues.append(
            f"Les pneus/bas de boîte englobante ne reposent pas à 0 ({ground_offset_y_meters:+.4f} m sur l'axe vertical)."
        )
    if global_bbox:
        cx, _, cz = global_bbox["center"]
        if abs(cx) > 0.1 or abs(cz) > 0.1:
            issues.append(
                f"Centre horizontal décalé par rapport à l'origine (X={global_bbox['center'][0]:.4f}, Z={global_bbox['center'][2]:.4f})."
            )
    if type_counts.get("Mesh", 0) == 1:
        issues.append("Un seul Mesh détecté : les pièces sont probablement fusionnées.")
    if total_faces > 500_000:
        issues.append(f"Nombre de faces élevé ({total_faces:,}) : à surveiller pour les performances mobiles iOS.")
    if automotive_parts["wheels"]["match_count"] == 0:
        issues.append("Aucune roue identifiable par nom dans la hiérarchie (vérification visuelle requise).")
    if automotive_parts["calipers"]["match_count"] == 0:
        issues.append("Aucun étrier identifiable par nom dans la hiérarchie.")
    if automotive_parts["headlights"]["match_count"] == 0:
        issues.append("Aucun phare identifiable par nom dans la hiérarchie.")

    # Incertitudes nécessitant un rendu 3D réel
    uncertainties: List[str] = [
        "Orientation réelle de l'avant du véhicule (+Z vs -Z ou axe latéral) : à confirmer visuellement.",
        "Qualité visuelle réelle des peintures, vernis (clearcoat), vitres, carbone et normales sous éclairage SceneKit/IBL.",
        "Indépendance physique des sous-pièces et exactitude des pivots de rotation des roues et de braquage.",
    ]
    if any(p["status"] in ("non_detecte_par_nom", "mesh_unique_a_verifier") for p in automotive_parts.values()):
        uncertainties.append(
            "Certaines pièces automobiles ne sont pas distinguables par leur nom seul (noms génériques ou regroupements possibles)."
        )

    return {
        "stage": {
            "up_axis": up_axis,
            "meters_per_unit": meters_per_unit,
            "default_prim": str(default_prim.GetPath()) if default_prim and default_prim.IsValid() else None,
            "has_time_samples": stage.HasAuthoredTimeCodeRange(),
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
            "total_faces": total_faces,
            "meshes_with_normals": has_normals_count,
            "meshes_with_uvs": has_uvs_count,
            "meshes_with_display_color": has_display_color_count,
            "prim_types": dict(type_counts.most_common()),
            "subdivision_schemes": dict(subdiv_schemes),
        },
        "geometry": {
            "global_bbox_stage_units": global_bbox,
            "dimensions_meters_estimated": dimensions_meters,
            "ground_offset_vertical_meters": ground_offset_y_meters,
            "top_meshes_by_faces": sorted(
                [
                    {
                        "path": m["path"],
                        "name": m["name"],
                        "vertices": m["vertex_count"],
                        "faces": m["face_count"],
                        "bbox_size": m.get("bbox", {}).get("size"),
                        "material": m.get("bound_material"),
                        "has_normals": m.get("has_normals"),
                        "uv_primvars": m.get("uv_primvars"),
                    }
                    for m in meshes
                ],
                key=lambda x: -x["faces"],
            )[:30],
        },
        "automotive_parts": automotive_parts,
        "materials": materials,
        "referenced_textures": referenced_textures,
        "hierarchy": hierarchy,
        "issues": issues,
        "uncertainties": uncertainties,
    }


def render_markdown_report(report: Dict[str, Any]) -> str:
    lines: List[str] = []
    lines.append("# AUTODROME — Audit technique automatisé des modèles USDZ")
    lines.append("")
    lines.append(f"- Date (UTC) : `{report['generated_at_utc']}`")
    lines.append(f"- Mode d'exécution : `{report['mode']}`")
    lines.append(f"- OpenUSD (`pxr`) : `{report['pxr_version'] or 'INDISPONIBLE'}`")
    lines.append(f"- Pillow (dimensions textures) : `{'Disponible' if report['has_pil'] else 'Absent'}`")
    lines.append(f"- Modèles analysés : **{len(report['models'])}** (3 actifs CC BY 4.0 + 2 supplémentaires CC BY 4.0)")
    lines.append(f"- Modèles CC BY-NC exclus de l'analyse commerciale : {', '.join(f'`{m}`' for m in EXCLUDED_NC_MODELS)}")
    lines.append("")

    # Tableau comparatif
    lines.append("## Comparatif synthétique")
    lines.append("")
    if report["mode"] == "openusd_full":
        lines.append("| Véhicule | Statut | Taille | Couche USD | Meshes | Faces | Matériaux | Textures | Axe / Échelle | Dim. (m) |")
        lines.append("| --- | --- | ---: | --- | ---: | ---: | ---: | ---: | --- | --- |")
        for m in report["models"]:
            if m.get("error"):
                lines.append(f"| {m['label']} | {m['status']} | — | ERREUR | — | — | — | — | — | {m['error']} |")
                continue
            c = m["container"]
            o = m["openusd"]
            usd_fmt = c["usd_layers"][0]["format"].split()[0] if c["usd_layers"] else "?"
            dims = o["geometry"]["dimensions_meters_estimated"]
            dims_str = f"{dims[0]:.2f}×{dims[1]:.2f}×{dims[2]:.2f}" if dims else "n/d"
            lines.append(
                f"| {m['label']} | `{m['status']}` | {c['file_size_human']} | {usd_fmt} | "
                f"{o['counts']['meshes']} | {o['counts']['total_faces']:,} | {o['counts']['materials']} | "
                f"{c['texture_count']} ({o['counts']['referenced_textures']} réf.) | "
                f"{o['stage']['up_axis']} / {o['stage']['meters_per_unit']} | {dims_str} |"
            )
    else:
        lines.append("| Véhicule | Statut | Taille | Couche USD | Taille USD | Textures | Poids textures |")
        lines.append("| --- | --- | ---: | --- | ---: | ---: | ---: |")
        for m in report["models"]:
            if m.get("error"):
                lines.append(f"| {m['label']} | {m['status']} | — | ERREUR | — | — | {m['error']} |")
                continue
            c = m["container"]
            usd_fmt = c["usd_layers"][0]["format"] if c["usd_layers"] else "?"
            usd_size = c["usd_layers"][0]["size_human"] if c["usd_layers"] else "?"
            lines.append(
                f"| {m['label']} | `{m['status']}` | {c['file_size_human']} | {usd_fmt} | "
                f"{usd_size} | {c['texture_count']} | {fmt_bytes(c['texture_total_bytes'])} |"
            )
    lines.append("")

    # Fiches détaillées
    for m in report["models"]:
        lines.append(f"## {m['label']}")
        lines.append("")
        lines.append(f"- Fichier : `{m['path']}`")
        lines.append(f"- Statut : `{m['status']}` | Licence : **{m['license']}**")
        lines.append(f"- Note : {m['note']}")
        if m.get("error"):
            lines.append(f"- **Erreur d'analyse** : `{m['error']}`")
            lines.append("")
            continue

        c = m["container"]
        lines.append(f"- Taille conteneur : **{c['file_size_human']}** ({c['zip_entry_count']} entrées ZIP)")
        for layer in c["usd_layers"]:
            lines.append(
                f"- Couche USD : `{layer['name']}` — {layer['format']}, {layer['size_human']}, "
                f"compress_type={layer['compress_type']}"
            )
        lines.append(f"- Textures embarquées : **{c['texture_count']}** ({fmt_bytes(c['texture_total_bytes'])})")
        if c["container_warnings"]:
            for w in c["container_warnings"]:
                lines.append(f"- ⚠️ Conteneur : {w}")

        if m.get("openusd"):
            o = m["openusd"]
            st = o["stage"]
            cnt = o["counts"]
            geo = o["geometry"]
            lines.append("")
            lines.append("### Structure & géométrie (OpenUSD)")
            lines.append("")
            lines.append(f"- `defaultPrim` : `{st['default_prim'] or 'aucun'}`")
            lines.append(f"- `upAxis` : `{st['up_axis']}` | `metersPerUnit` : `{st['meters_per_unit']}`")
            lines.append(
                f"- Prims : **{cnt['total_prims']}** (profondeur max : {cnt['max_depth']}) — "
                f"{cnt['xforms']} Xform, {cnt['meshes']} Mesh, {cnt['materials']} Material, {cnt['shaders']} Shader"
            )
            lines.append(
                f"- Sommets totaux : **{cnt['total_vertices']:,}** | Faces totales : **{cnt['total_faces']:,}**"
            )
            lines.append(
                f"- Attributs géométriques : normales sur {cnt['meshes_with_normals']}/{cnt['meshes']} meshes, "
                f"UVs sur {cnt['meshes_with_uvs']}/{cnt['meshes']} meshes"
            )
            if geo["global_bbox_stage_units"]:
                gb = geo["global_bbox_stage_units"]
                lines.append(
                    f"- Boîte englobante (unités stage) : min `{gb['min']}` / max `{gb['max']}` / "
                    f"taille `{gb['size']}` / centre `{gb['center']}`"
                )
            if geo["dimensions_meters_estimated"]:
                lines.append(
                    f"- Dimensions estimées en mètres : `{geo['dimensions_meters_estimated']}` "
                    f"| décalage vertical au sol : `{geo['ground_offset_vertical_meters']} m`"
                )

            # Top meshes
            if geo["top_meshes_by_faces"]:
                lines.append("")
                lines.append("### Principaux meshes (par nombre de faces)")
                lines.append("")
                lines.append("| Mesh | Faces | Sommets | Taille bbox | Normales | UVs |")
                lines.append("| --- | ---: | ---: | --- | --- | --- |")
                for mesh in geo["top_meshes_by_faces"][:15]:
                    uvs = ", ".join(mesh["uv_primvars"]) if mesh["uv_primvars"] else "non"
                    lines.append(
                        f"| `{mesh['name']}` | {mesh['faces']:,} | {mesh['vertices']:,} | "
                        f"`{mesh['bbox_size']}` | {'oui' if mesh['has_normals'] else 'non'} | {uvs} |"
                    )

            # Éléments automobiles
            lines.append("")
            lines.append("### Vérification des éléments automobiles (hiérarchie réelle)")
            lines.append("")
            lines.append("| Catégorie | Statut | Mesh | Xform | Exemples |")
            lines.append("| --- | --- | ---: | ---: | --- |")
            for cat_key, cat in o["automotive_parts"].items():
                examples = ", ".join(f"`{x['name']}`" for x in cat["matches"][:4]) or "—"
                if cat["match_count"] > 4:
                    examples += f" (+{cat['match_count'] - 4})"
                lines.append(
                    f"| {cat['label']} | `{cat['status']}` | {cat['mesh_match_count']} | "
                    f"{cat['xform_match_count']} | {examples} |"
                )

            # Matériaux
            lines.append("")
            lines.append(f"### Matériaux ({len(o['materials'])})")
            lines.append("")
            if o["materials"]:
                lines.append("| Matériau | Shader | Couleur | Métal | Rugosité | Opacité | Clearcoat | Textures |")
                lines.append("| --- | --- | --- | --- | --- | --- | --- | --- |")
                for mat in o["materials"][:35]:
                    sh_id = mat["surface_shader"]["id"] if mat["surface_shader"] else "—"
                    inps = mat["inputs"]
                    def cell(k: str) -> str:
                        if k not in inps:
                            return "—"
                        v = inps[k]
                        if "connected_sources" in v and v["connected_sources"]:
                            tf = v["connected_sources"][0].get("texture_file")
                            return f"tex:`{Path(tf).name}`" if tf else "connecté"
                        return str(v.get("value", "—"))
                    tex_count = len(mat["textures_used"])
                    lines.append(
                        f"| `{mat['name']}` | `{sh_id}` | {cell('diffuseColor')} | {cell('metallic')} | "
                        f"{cell('roughness')} | {cell('opacity')} | {cell('clearcoat')} | {tex_count} |"
                    )
                if len(o["materials"]) > 35:
                    lines.append(f"| *… (+{len(o['materials']) - 35} autres matériaux dans AUDIT_USDZ.json)* | | | | | | | |")
            else:
                lines.append("Aucun prim `Material` trouvé.")

            # Problèmes & incertitudes
            lines.append("")
            lines.append("### Points techniques relevés")
            lines.append("")
            if o["issues"]:
                for issue in o["issues"]:
                    lines.append(f"- {issue}")
            else:
                lines.append("- Aucune anomalie structurelle automatique détectée.")

            lines.append("")
            lines.append("### Incertitudes nécessitant un rendu 3D réel")
            lines.append("")
            for u in o["uncertainties"]:
                lines.append(f"- {u}")

            # Aperçu hiérarchie (tronqué dans le Markdown, complet dans le JSON)
            lines.append("")
            lines.append("### Extrait de la hiérarchie (50 premiers nœuds, complet dans `AUDIT_USDZ.json`)")
            lines.append("")
            lines.append("```text")
            for node in o["hierarchy"][:50]:
                indent = "  " * min(node["depth"], 8)
                extra = ""
                if node["type"] == "Mesh":
                    extra = f" [faces={node.get('face_count', 0)}, v={node.get('vertex_count', 0)}]"
                lines.append(f"{indent}{node['name']} ({node['type']}){extra}")
            if len(o["hierarchy"]) > 50:
                lines.append(f"... (+{len(o['hierarchy']) - 50} nœuds dans AUDIT_USDZ.json)")
            lines.append("```")
        else:
            lines.append("")
            lines.append("*Inspection OpenUSD non exécutée (mode `--container-only`).*")
            if c["textures"]:
                lines.append("")
                lines.append("### Textures embarquées (aperçu)")
                lines.append("")
                lines.append("| Fichier | Taille | Dimensions |")
                lines.append("| --- | ---: | --- |")
                for t in c["textures"][:12]:
                    dim = f"{t['width']}×{t['height']}" if t.get("width") else "n/d"
                    lines.append(f"| `{t['name']}` | {t['size_human']} | {dim} |")
                if len(c["textures"]) > 12:
                    lines.append(f"| *… (+{len(c['textures']) - 12} autres)* | | |")

        lines.append("")

    return "\n".join(lines).rstrip() + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description="Audit technique des modèles USDZ d'AUTODROME.")
    parser.add_argument(
        "--repo-root",
        default=".",
        help="Racine du dépôt AUTODROME (défaut : .).",
    )
    parser.add_argument(
        "--output-dir",
        default="audit_output",
        help="Dossier de sortie pour AUDIT_USDZ.md et AUDIT_USDZ.json.",
    )
    parser.add_argument(
        "--container-only",
        action="store_true",
        help="N'inspecter que les conteneurs ZIP/USDZ et textures (sans OpenUSD).",
    )
    args = parser.parse_args()

    if not args.container_only and not HAS_PXR:
        print(
            "ERREUR : Le module OpenUSD (`pxr`) n'est pas disponible dans cet environnement.",
            file=sys.stderr,
        )
        if PXR_IMPORT_ERROR:
            print(f"Détail de l'import : {PXR_IMPORT_ERROR}", file=sys.stderr)
        print(
            "Installez `usd-core` (Python 3.10–3.14) ou relancez avec `--container-only` "
            "pour un contrôle limité au conteneur.",
            file=sys.stderr,
        )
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
        "schema_version": 1,
        "generated_at_utc": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
        "mode": "container_only" if args.container_only else "openusd_full",
        "pxr_version": pxr_version,
        "has_pil": HAS_PIL,
        "excluded_non_commercial_models": EXCLUDED_NC_MODELS,
        "models": [],
    }

    for spec in TARGET_MODELS:
        model_path = repo_root / spec["path"]
        entry: Dict[str, Any] = dict(spec)
        if not model_path.is_file():
            entry["error"] = f"Fichier introuvable : {spec['path']}"
            report["models"].append(entry)
            continue

        entry["container"] = inspect_container(model_path)
        if not args.container_only:
            try:
                entry["openusd"] = inspect_stage_pxr(model_path)
            except Exception as exc:
                entry["error"] = f"Échec analyse OpenUSD : {type(exc).__name__}: {exc}"
        report["models"].append(entry)

    json_path = out_dir / "AUDIT_USDZ.json"
    md_path = out_dir / "AUDIT_USDZ.md"

    json_path.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    md_path.write_text(render_markdown_report(report), encoding="utf-8")

    print(f"Audit terminé ({report['mode']}).")
    print(f"- Markdown : {md_path}")
    print(f"- JSON     : {json_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
