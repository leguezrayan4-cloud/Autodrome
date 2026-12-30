#!/usr/bin/env python3
"""
AUTODROME — Audit technique automatisé et fiabilisé des modèles USDZ (v4.1).

Analyse les 3 modèles actifs (CC BY 4.0) et les 2 modèles supplémentaires
compatibles (CC BY 4.0) à l'aide d'OpenUSD (`pxr`) sans jamais modifier les
fichiers USDZ originaux.

Améliorations v3 :
  1. 4 boîtes englobantes distinctes : pseudo-root, defaultPrim, tous les meshes,
     meshes hors parasites candidats (+ alerte si des meshes sont hors defaultPrim).
  2. Déduplication des groupes (Xform/Scope) et de leurs Mesh enfants dans la
     détection des pièces automobiles + heuristique géométrique optionnelle (roues).
  3. Orientation multi-indices (axe longitudinal, empattement/voie des roues,
     symétrie G/D, phares/feux arrière, rotations racine, contradictions).
  4. Estimation de triangulation clairement distinguée des faces/sommets exacts,
     avec avertissement sur les n-gons.
  5. Scan réel des attributs animés (`GetNumTimeSamples` / `GetTimeSamples`).
  6. Parcours récursif des réseaux de shaders (détection des textures indirectes)
     et comparaison par chemin complet (détection des collisions de basename).
  7. Détection multi-critères des objets parasites avec niveau de confiance.
  8. Décomposition avancée des matrices 4x4 (rotation, échelle non uniforme,
     échelle négative / déterminant, cisaillement).
  9. Statut explicite par modèle : `complet`, `partiel`, ou `échoué` (références
     cassées, textures illisibles, USDZ invalide, couches absentes, erreurs OpenUSD).
"""

from __future__ import annotations

import argparse
import datetime as dt
import io
import json
import math
import posixpath
import re
import sys
import zipfile
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any, Dict, List, Optional, Set, Tuple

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

AUTODROME_TARGET_CONVENTION = {
    "root_name": "Vehicle_Root",
    "meters_per_unit": 1.0,
    "up_axis": "+Y",
    "forward_axis": "-Z",
    "right_axis": "+X",
    "origin": "Centre de l'empattement au niveau du sol (Y = 0)",
}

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


def normalize_tex_ref(tex_ref: str, base_dir: str = "") -> str:
    """Normalise un chemin de texture POSIX sans supprimer de caractères valides d'un nom de fichier."""
    ref = tex_ref.replace("\\", "/")
    if base_dir and not ref.startswith("/"):
        ref = posixpath.join(base_dir.replace("\\", "/"), ref)
    norm = posixpath.normpath(ref)
    if norm.startswith("./"):
        norm = norm[2:]
    if norm.startswith("/"):
        norm = norm[1:]
    return norm


def extract_asset_path_info(val: Any, base_dir: str = "") -> Dict[str, Any]:
    """Analyse un Sdf.AssetPath ou str sans perdre resolvedPath ni masquer les chemins hors conteneur."""
    raw_path = ""
    resolved_path = ""
    if HAS_PXR and isinstance(val, Sdf.AssetPath):
        raw_path = str(val.path or "")
        resolved_path = str(val.resolvedPath or "")
    elif hasattr(val, "path") and hasattr(val, "resolvedPath"):
        raw_path = str(getattr(val, "path") or "")
        resolved_path = str(getattr(val, "resolvedPath") or "")
    elif val is not None:
        raw_path = str(val)

    chosen = raw_path if raw_path else resolved_path
    unix_chosen = chosen.replace("\\", "/")
    is_absolute = unix_chosen.startswith("/") or bool(re.match(r"^[A-Za-z]:/", unix_chosen))
    joined = unix_chosen
    if base_dir and unix_chosen and not is_absolute:
        joined = posixpath.join(base_dir.replace("\\", "/"), unix_chosen)
    norm_check = posixpath.normpath(joined) if joined else ""
    escapes_container = (
        norm_check == ".."
        or norm_check.startswith("../")
        or "/../" in f"/{norm_check}/"
    )
    if not chosen:
        status = "vide"
    elif is_absolute:
        status = "chemin_absolu_suspect"
    elif escapes_container:
        status = "sort_du_conteneur_usdz"
    else:
        status = "relatif_valide_syntaxe"
    return {
        "raw_path": raw_path,
        "resolved_path": resolved_path,
        "normalized_path": normalize_tex_ref(chosen, base_dir) if chosen and not escapes_container and not is_absolute else norm_check,
        "is_absolute": is_absolute,
        "escapes_container": escapes_container,
        "resolution_status": status,
    }


def is_descendant_of(child_path: str, parent_path: str) -> bool:
    if not parent_path or parent_path == "/":
        return True
    return child_path == parent_path or child_path.startswith(parent_path.rstrip("/") + "/")


def estimate_triangles_from_face_counts(face_counts: Any) -> Dict[str, Any]:
    """Estime le nombre de triangles en éventail (exact uniquement pour polygones convexes)."""
    tris = 0
    quads = 0
    ngons = 0
    degenerate = 0
    est_triangles = 0
    if face_counts is not None:
        for c in face_counts:
            ci = int(c)
            if ci < 3:
                degenerate += 1
            elif ci == 3:
                tris += 1
                est_triangles += 1
            elif ci == 4:
                quads += 1
                est_triangles += 2
            else:
                ngons += 1
                est_triangles += ci - 2
    return {
        "triangles": tris,
        "quads": quads,
        "ngons": ngons,
        "degenerate_faces": degenerate,
        "est_triangles_fan": est_triangles,
        "requires_true_triangulation": ngons > 0,
    }


def inspect_container(usdz_path: Path) -> Dict[str, Any]:
    info: Dict[str, Any] = {
        "file_size_bytes": usdz_path.stat().st_size,
        "file_size_human": fmt_bytes(usdz_path.stat().st_size),
        "zip_valid": False,
        "zip_entry_count": 0,
        "usd_layers": [],
        "textures": [],
        "texture_count": 0,
        "texture_total_bytes": 0,
        "textures_1x1": [],
        "unreadable_textures": [],
        "texture_basename_collisions": {},
        "other_entries": [],
        "container_warnings": [],
        "container_errors": [],
        "checks_not_performed": [],
        "alignment_64_ok": None,
        "misaligned_entries": [],
    }
    if not HAS_PIL:
        info["checks_not_performed"].append("Lecture des dimensions/intégrité des images (Pillow absent).")
    info["checks_not_performed"].append("Validation officielle Apple usdchecker (non invoquée par ce script).")
    try:
        raw_bytes = usdz_path.read_bytes()
        with zipfile.ZipFile(usdz_path, "r") as zf:
            info["zip_valid"] = True
            infolist = zf.infolist()
            info["zip_entry_count"] = len(infolist)
            by_basename: Dict[str, List[str]] = defaultdict(list)
            for idx, entry in enumerate(infolist):
                # Vérification d'alignement 64 octets du payload ZIP (spécification USDZ)
                hdr_off = entry.header_offset
                if hdr_off + 30 <= len(raw_bytes):
                    fname_len = int.from_bytes(raw_bytes[hdr_off + 26 : hdr_off + 28], "little")
                    extra_len = int.from_bytes(raw_bytes[hdr_off + 28 : hdr_off + 30], "little")
                    data_off = hdr_off + 30 + fname_len + extra_len
                    if data_off % 64 != 0:
                        info["misaligned_entries"].append(
                            {"name": entry.filename, "data_offset": data_off, "mod_64": data_off % 64}
                        )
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
                    norm = normalize_tex_ref(entry.filename)
                    by_basename[Path(norm).name.lower()].append(norm)
                    tex_entry: Dict[str, Any] = {
                        "name": entry.filename,
                        "normalized_name": norm,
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
                            info["unreadable_textures"].append(
                                {"name": entry.filename, "error": str(exc)}
                            )
                    info["textures"].append(tex_entry)
                    info["texture_total_bytes"] += entry.file_size
                else:
                    info["other_entries"].append(
                        {"name": entry.filename, "size_bytes": entry.file_size}
                    )
            info["texture_count"] = len(info["textures"])
            info["textures"].sort(key=lambda t: -t["size_bytes"])
            info["texture_basename_collisions"] = {
                bn: paths for bn, paths in by_basename.items() if len(paths) > 1
            }
            info["alignment_64_ok"] = len(info["misaligned_entries"]) == 0
            if info["misaligned_entries"]:
                info["container_warnings"].append(
                    f"{len(info['misaligned_entries'])} entrée(s) non alignée(s) sur 64 octets (exigence USDZ)."
                )
            if not info["usd_layers"]:
                info["container_errors"].append("Aucune couche USD (.usd/.usda/.usdc) trouvée dans le conteneur USDZ.")
            else:
                if info["usd_layers"][0]["index"] != 0:
                    info["container_warnings"].append(
                        "La première entrée du conteneur USDZ n'est pas le fichier USD principal."
                    )
                if info["usd_layers"][0]["size_bytes"] == 0:
                    info["container_errors"].append("La couche USD principale est vide (0 octet).")
    except zipfile.BadZipFile as exc:
        info["container_errors"].append(f"Archive USDZ invalide : {exc}")
    except Exception as exc:
        info["container_errors"].append(f"Erreur lecture conteneur : {type(exc).__name__}: {exc}")
    return info


def _input_has_authored_value(inp: Any) -> bool:
    """Vérifie de façon compatible OpenUSD 0.26.11 si un UsdShade.Input a une valeur définie."""
    if not inp:
        return False
    attr = inp.GetAttr()
    return bool(attr and attr.HasAuthoredValue())


def _walk_shader_graph_textures(
    start_inp: Any,
    visited_prims: Optional[Set[str]] = None,
    depth: int = 0,
    max_depth: int = 12,
) -> List[Dict[str, Any]]:
    """Parcourt récursivement les connexions de shaders pour retrouver textures directes et indirectes."""
    if visited_prims is None:
        visited_prims = set()
    if not start_inp or depth > max_depth or not start_inp.HasConnectedSource():
        return []
    conn_result = UsdShade.ConnectableAPI.GetConnectedSources(start_inp)
    sources = conn_result[0] if isinstance(conn_result, tuple) else conn_result
    found: List[Dict[str, Any]] = []
    for src in sources or []:
        if not src or not getattr(src, "source", None):
            continue
        src_prim = src.source.GetPrim()
        if not src_prim or not src_prim.IsValid():
            continue
        sp_str = str(src_prim.GetPath())
        if sp_str in visited_prims:
            continue
        visited_prims.add(sp_str)

        src_shader = UsdShade.Shader(src_prim)
        sh_id = None
        if src_shader and src_shader.GetIdAttr():
            raw_id = src_shader.GetIdAttr().Get()
            sh_id = str(raw_id) if raw_id is not None else None

        file_inp = src_shader.GetInput("file") if src_shader else None
        if file_inp and file_inp.Get():
            entry: Dict[str, Any] = {
                "source_prim": sp_str,
                "source_name": str(getattr(src, "sourceName", "")),
                "source_id": sh_id,
                "texture_file": safe_value(file_inp.Get()),
                "depth": depth,
            }
            cs_inp = src_shader.GetInput("sourceColorSpace")
            if cs_inp and cs_inp.Get() is not None:
                entry["color_space"] = str(cs_inp.Get())
            st_inp = src_shader.GetInput("st")
            if st_inp and st_inp.HasConnectedSource():
                st_conn = UsdShade.ConnectableAPI.GetConnectedSources(st_inp)
                st_sources = st_conn[0] if isinstance(st_conn, tuple) else st_conn
                if st_sources and getattr(st_sources[0], "source", None):
                    uv_prim = st_sources[0].source.GetPrim()
                    if uv_prim and uv_prim.IsValid():
                        uv_shader = UsdShade.Shader(uv_prim)
                        vn = uv_shader.GetInput("varname") if uv_shader else None
                        if vn and vn.Get() is not None:
                            entry["uv_primvar"] = str(vn.Get())
            found.append(entry)

        # Continuer récursivement sur les inputs connectés du shader intermédiaire
        if src_shader:
            for sub_inp in src_shader.GetInputs():
                if sub_inp and sub_inp.GetBaseName() == "st":
                    continue
                if sub_inp and sub_inp.HasConnectedSource():
                    found.extend(_walk_shader_graph_textures(sub_inp, visited_prims, depth + 1, max_depth))
    return found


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
        links = _walk_shader_graph_textures(inp)
        if links:
            result["connected_sources"] = links
    if has_authored:
        val = inp.Get()
        if val is not None:
            result["value"] = safe_value(val)
    return result


def inspect_materials(stage: Any, container_textures: List[Dict[str, Any]]) -> Tuple[List[Dict[str, Any]], List[str], Dict[str, Any]]:
    materials: List[Dict[str, Any]] = []
    referenced_textures: Set[str] = set()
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
                            norm_tex = normalize_tex_ref(str(tex))
                            referenced_textures.add(norm_tex)
                            if norm_tex not in mat_data["textures_used"]:
                                mat_data["textures_used"].append(norm_tex)
                        cs = (link.get("color_space") or "").lower()
                        if inp_name == "normal" and cs == "srgb":
                            mat_data["inconsistencies"].append("normal_map_en_srgb")
                        if inp_name in ("roughness", "metallic", "occlusion") and cs == "srgb":
                            mat_data["inconsistencies"].append(f"{inp_name}_map_en_srgb")
                        if inp_name == "diffuseColor" and cs == "raw":
                            mat_data["inconsistencies"].append("diffuse_map_en_raw")

            inps = mat_data["inputs"]
            op = inps.get("opacity", {})
            if "connected_sources" in op:
                mat_data["flags"].append("transparent_map")
            elif isinstance(op.get("value"), (int, float)) and op["value"] < 0.999:
                mat_data["flags"].append(f"transparent_scalar({op['value']})")
            if any(f.startswith("transparent") for f in mat_data["flags"]):
                transparent_materials.append(mat_data["name"])

            em = inps.get("emissiveColor", {})
            if "connected_sources" in em:
                mat_data["flags"].append("emissive_map")
            elif isinstance(em.get("value"), list) and any(v > 0.001 for v in em["value"]):
                mat_data["flags"].append(f"emissive_scalar({em['value']})")
            if any(f.startswith("emissive") for f in mat_data["flags"]):
                emissive_materials.append(mat_data["name"])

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
                    tf = normalize_tex_ref(str(safe_value(file_inp.Get())))
                    sh_entry["file"] = tf
                    referenced_textures.add(tf)
                    if tf not in mat_data["textures_used"]:
                        mat_data["textures_used"].append(tf)
                mat_data["shaders"].append(sh_entry)

        if mat_data["inconsistencies"]:
            inconsistent_materials.append({"name": mat_data["name"], "issues": mat_data["inconsistencies"]})
        materials.append(mat_data)

    # Correspondance stricte par chemin normalisé complet (sans confondre des homonymes)
    embedded_paths = {t.get("normalized_name") or normalize_tex_ref(t["name"]) for t in container_textures}
    unused_textures = sorted(embedded_paths - referenced_textures)
    missing_references = sorted(referenced_textures - embedded_paths)

    summary = {
        "map_counts": dict(map_counts),
        "transparent_materials": transparent_materials,
        "emissive_materials": emissive_materials,
        "inconsistent_materials": inconsistent_materials,
        "unused_embedded_textures": unused_textures,
        "broken_texture_references": missing_references,
        "textures_1x1": [t["name"] for t in container_textures if t.get("is_1x1")],
    }
    return materials, sorted(referenced_textures), summary


def decompose_rows_3x3(rows: List[List[float]], translation: Optional[List[float]] = None) -> Dict[str, Any]:
    """Décompose une base 3x3 (lignes d'une Gf.Matrix4d) : échelle, non-uniformité, négatif, cisaillement, rotation."""
    r0, r1, r2 = rows[0], rows[1], rows[2]

    def norm(v: List[float]) -> float:
        return math.sqrt(sum(c * c for c in v))

    def dot(a: List[float], b: List[float]) -> float:
        return sum(a[i] * b[i] for i in range(3))

    sx, sy, sz = norm(r0), norm(r1), norm(r2)
    det = (
        r0[0] * (r1[1] * r2[2] - r1[2] * r2[1])
        - r0[1] * (r1[0] * r2[2] - r1[2] * r2[0])
        + r0[2] * (r1[0] * r2[1] - r1[1] * r2[0])
    )
    has_shear = False
    if sx > 1e-8 and sy > 1e-8 and sz > 1e-8:
        n0 = [c / sx for c in r0]
        n1 = [c / sy for c in r1]
        n2 = [c / sz for c in r2]
        if max(abs(dot(n0, n1)), abs(dot(n0, n2)), abs(dot(n1, n2))) > 1e-3:
            has_shear = True
        has_rotation = (
            abs(n0[0] - 1.0) > 1e-3 or abs(n1[1] - 1.0) > 1e-3 or abs(n2[2] - 1.0) > 1e-3
        )
    else:
        has_rotation = False

    min_s = min(sx, sy, sz)
    max_s = max(sx, sy, sz)
    is_non_uniform = (min_s > 1e-8 and (max_s / min_s) > 1.01) or (min_s <= 1e-8 and max_s > 1e-8)
    has_odd_negative_scale = det < -1e-8
    decomposition_exact = (not has_shear) and (not has_odd_negative_scale)
    note = (
        "Décomposition exacte non garantie (cisaillement ou réflexion/échelle négative présente). "
        "Note : un nombre pair d'axes négatifs produit det > 0 et peut se confondre avec une rotation de 180°."
        if not decomposition_exact
        else "Base orthogonale directe (déterminant positif sans cisaillement) ; échelles négatives paires indiscernables d'une rotation 180° sans historique des xformOps."
    )
    return {
        "world_translation": round_list(translation, 4) if translation is not None else None,
        "world_scale_axes": [round(sx, 6), round(sy, 6), round(sz, 6)],
        "determinant_3x3": round(det, 6),
        "is_non_uniform_scale": is_non_uniform,
        "has_negative_scale": has_odd_negative_scale,
        "has_shear": has_shear,
        "has_rotation": has_rotation,
        "decomposition_exact": decomposition_exact,
        "decomposition_note": note,
    }


def decompose_world_matrix(mat: Any) -> Dict[str, Any]:
    try:
        t = list(mat.ExtractTranslation())
        rows = [list(mat.GetRow3(0)), list(mat.GetRow3(1)), list(mat.GetRow3(2))]
        return decompose_rows_3x3(rows, t)
    except Exception:
        return {
            "world_translation": None,
            "world_scale_axes": None,
            "determinant_3x3": None,
            "is_non_uniform_scale": False,
            "has_negative_scale": False,
            "has_shear": False,
            "has_rotation": False,
        }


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
    try:
        mat = xform_cache.GetLocalToWorldTransform(prim)
        decomp = decompose_world_matrix(mat)
    except Exception:
        decomp = decompose_rows_3x3([[1, 0, 0], [0, 1, 0], [0, 0, 1]], None)
    decomp["local_ops"] = local_ops
    return decomp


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


def detect_parasitic_candidates(
    meshes: List[Dict[str, Any]],
    up_axis: str,
    meters_per_unit: float,
    overall_center_m: Optional[List[float]] = None,
) -> List[Dict[str, Any]]:
    """Détection multi-critères des objets parasites (ne conclut jamais sur le nom seul)."""
    candidates: List[Dict[str, Any]] = []
    up_idx = 1 if up_axis.upper() == "Y" else 2
    horiz_indices = [i for i in range(3) if i != up_idx]

    for m in meshes:
        signals: List[str] = []
        name = m["name"]
        name_hit = any(rx.search(name) for rx in PARASITIC_NAME_PATTERNS)
        if name_hit:
            signals.append("nom_suspect")
        if m.get("face_count", 0) == 0:
            signals.append("mesh_vide_0_face")
        bbox = m.get("bbox")
        if bbox and meters_per_unit:
            dims_m = [bbox["size"][i] * meters_per_unit for i in range(3)]
            h_max = max(dims_m[horiz_indices[0]], dims_m[horiz_indices[1]])
            v_size = dims_m[up_idx]
            if h_max > 1.5 and v_size < 0.03 and m.get("face_count", 0) <= 24:
                signals.append("geometrie_plane_etendue_peu_de_faces")
            if overall_center_m is not None:
                c_m = [bbox["center"][i] * meters_per_unit for i in range(3)]
                dist = math.sqrt(sum((c_m[i] - overall_center_m[i]) ** 2 for i in horiz_indices))
                if dist > 6.0:
                    signals.append(f"eloigne_du_centre({dist:.1f}m)")
        mat_name = (m.get("bound_material") or "").lower()
        if any(k in mat_name for k in ("shadow", "plane", "ground", "backdrop")):
            signals.append("materiau_decor_ou_ombre")

        if not signals:
            continue
        # Pondération multi-critères : le nom seul = confiance faible
        # Confiance élevée uniquement si géométrie clairement parasite (vide ou plan étendu + indice complémentaire).
        # Un nom seul (ex. Plane_*, Ground) ou un simple objet de grille reste en confiance faible et N'EST JAMAIS exclu.
        if "mesh_vide_0_face" in signals or (
            "geometrie_plane_etendue_peu_de_faces" in signals
            and ("nom_suspect" in signals or "materiau_decor_ou_ombre" in signals)
        ):
            confidence = "élevée"
        elif "geometrie_plane_etendue_peu_de_faces" in signals or (
            len(signals) >= 2 and "nom_suspect" not in signals
        ):
            confidence = "moyenne"
        else:
            confidence = "faible"

        candidates.append(
            {
                "path": m["path"],
                "name": name,
                "faces": m.get("face_count", 0),
                "bbox_size": bbox["size"] if bbox else None,
                "bound_material": m.get("bound_material"),
                "signals": signals,
                "confidence": confidence,
                "excluded_from_filtered_bbox": confidence == "élevée",
            }
        )
    return candidates


def _is_pivot_usable(item: Dict[str, Any], meters_per_unit: float = 1.0) -> bool:
    wt = item.get("world_translation")
    bc = item.get("bbox_center")
    if wt is None or bc is None:
        return False
    dist = math.sqrt(sum((wt[i] - bc[i]) ** 2 for i in range(3))) * meters_per_unit
    return dist <= 0.15


def detect_geometric_wheel_hypotheses(
    meshes: List[Dict[str, Any]],
    up_axis: str,
    meters_per_unit: float,
    overall_bbox: Optional[Dict[str, Any]],
) -> List[Dict[str, Any]]:
    """Heuristique géométrique pure (hypothèse non confirmée) pour repérer des roues non nommées."""
    if not overall_bbox or not meters_per_unit:
        return []
    up_idx = 1 if up_axis.upper() == "Y" else 2
    floor_m = overall_bbox["min"][up_idx] * meters_per_unit
    hypotheses: List[Dict[str, Any]] = []
    for m in meshes:
        bb = m.get("bbox")
        if not bb or m.get("face_count", 0) < 20:
            continue
        dims_m = [bb["size"][i] * meters_per_unit for i in range(3)]
        min_y_m = bb["min"][up_idx] * meters_per_unit
        d_sorted = sorted(dims_m)
        # Roue plausible : largeur 0.12-0.50m, diamètre 0.40-0.95m, quasi circulaire, proche du sol
        if (
            0.12 <= d_sorted[0] <= 0.55
            and 0.40 <= d_sorted[1] <= 0.95
            and 0.40 <= d_sorted[2] <= 0.95
            and d_sorted[2] / max(d_sorted[1], 1e-6) <= 1.25
            and abs(min_y_m - floor_m) <= 0.15
        ):
            hypotheses.append(
                {
                    "path": m["path"],
                    "name": m["name"],
                    "dims_m": [round(x, 3) for x in dims_m],
                    "bbox_center": bb["center"],
                    "source": "hypothèse_géométrique",
                }
            )
    return hypotheses[:20]


def classify_automotive_parts(
    prims_info: List[Dict[str, Any]],
    meters_per_unit: float = 1.0,
) -> Dict[str, Any]:
    results: Dict[str, Any] = {}
    candidate_prims = [p for p in prims_info if p["type"] in ("Mesh", "Xform", "Scope")]

    for category, rule in PART_RULES.items():
        inc = [re.compile(pat, re.IGNORECASE) for pat in rule["include"]]
        exc = [re.compile(pat, re.IGNORECASE) for pat in rule["exclude"]]
        raw_matches = []
        for p in candidate_prims:
            name = p["name"]
            if any(rx.search(name) for rx in exc):
                continue
            if any(rx.search(name) for rx in inc):
                item = {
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
                item["pivot_usable"] = _is_pivot_usable(item, meters_per_unit)
                raw_matches.append(item)

        # Déduplication hiérarchique : ne pas compter un groupe Xform ET ses Mesh enfants comme indépendants
        matched_paths = sorted(m["path"] for m in raw_matches)
        top_level_paths: List[str] = []
        for mp in matched_paths:
            if not any(is_descendant_of(mp, tp) and mp != tp for tp in top_level_paths):
                top_level_paths.append(mp)

        independent_components = [m for m in raw_matches if m["path"] in set(top_level_paths)]
        xform_containers = [m for m in raw_matches if m["type"] == "Xform"]
        scope_groups = [m for m in raw_matches if m["type"] == "Scope"]
        mesh_matches = [m for m in raw_matches if m["type"] == "Mesh"]
        # Les Xform/Scope NE SONT PAS comptés comme pièces géométriques indépendantes : seuls les Mesh le sont.
        geometric_mesh_paths = sorted(m["path"] for m in mesh_matches)
        pivot_usable_count = sum(1 for m in independent_components if m["pivot_usable"])

        if not raw_matches:
            status = "non_detecte_par_nom"
            confidence = "incertaine"
        elif len(mesh_matches) >= 2:
            status = "meshes_geometriques_separes_candidats"
            confidence = "probable_par_nom"
        elif len(mesh_matches) == 1:
            status = "mesh_unique_a_verifier"
            confidence = "probable_par_nom"
        else:
            status = "conteneur_xform_ou_scope_sans_mesh_nomme"
            confidence = "incertaine"

        results[category] = {
            "label": rule["label"],
            "status": status,
            "confidence": confidence,
            "raw_match_count": len(raw_matches),
            "independent_component_count": len(independent_components),
            "geometric_piece_count": len(geometric_mesh_paths),
            "xform_container_count": len(xform_containers),
            "scope_group_count": len(scope_groups),
            "group_container_count": len(xform_containers) + len(scope_groups),
            "mesh_match_count": len(mesh_matches),
            "pivot_usable_count": pivot_usable_count,
            "independent_components": independent_components[:30],
            "truncated": len(independent_components) > 30,
        }
    return results


def analyze_orientation_clues(
    bbox_meters: Optional[List[float]],
    up_axis: str,
    automotive_parts: Dict[str, Any],
    root_transforms: Optional[List[Dict[str, Any]]] = None,
) -> Dict[str, Any]:
    clues: Dict[str, Any] = {
        "dominant_longitudinal_axis": None,
        "probable_forward_direction": "indéterminé",
        "confidence": "faible",
        "evidence": [],
        "contradictions": [],
        "visually_confirmed": False,
    }
    axis_from_bbox = None
    if bbox_meters:
        up_idx = 1 if up_axis.upper() == "Y" else 2
        if up_idx == 1:
            span_x, span_z = bbox_meters[0], bbox_meters[2]
            if span_z > span_x * 1.15:
                axis_from_bbox = "Z"
                clues["evidence"].append(f"Envergure horizontale : Z={span_z:.2f} m > X={span_x:.2f} m.")
            elif span_x > span_z * 1.15:
                axis_from_bbox = "X"
                clues["evidence"].append(f"Envergure horizontale : X={span_x:.2f} m > Z={span_z:.2f} m.")
            else:
                clues["evidence"].append(f"Envergure horizontale presque carrée : X={span_x:.2f} m, Z={span_z:.2f} m.")

    # Disposition des roues indépendantes
    wheel_centers = [
        m["bbox_center"]
        for m in automotive_parts["wheels"]["independent_components"]
        if m.get("bbox_center")
    ]
    axis_from_wheels = None
    if len(wheel_centers) >= 4:
        xs = [c[0] for c in wheel_centers]
        zs = [c[2] for c in wheel_centers]
        span_wx = max(xs) - min(xs)
        span_wz = max(zs) - min(zs)
        if span_wz > span_wx * 1.05:
            axis_from_wheels = "Z"
        elif span_wx > span_wz * 1.05:
            axis_from_wheels = "X"
        clues["evidence"].append(
            f"Disposition de {len(wheel_centers)} roues indépendantes : écart X={span_wx:.3f}, écart Z={span_wz:.3f}."
        )
        # Symétrie G/D approximative
        mid_lat = (sum(xs) / len(xs)) if axis_from_wheels == "Z" else (sum(zs) / len(zs))
        clues["evidence"].append(f"Axe de symétrie latéral moyen des roues : {mid_lat:+.3f}.")

    if axis_from_bbox and axis_from_wheels and axis_from_bbox != axis_from_wheels:
        clues["contradictions"].append(
            f"Contradiction d'axe : bbox indique {axis_from_bbox} alors que l'écartement des roues indique {axis_from_wheels}."
        )
    dom = axis_from_wheels or axis_from_bbox
    clues["dominant_longitudinal_axis"] = dom

    # Indices feux avant / arrière
    hl_centers = [m["bbox_center"] for m in automotive_parts["headlights"]["independent_components"] if m.get("bbox_center")]
    tl_centers = [m["bbox_center"] for m in automotive_parts["taillights_brakes"]["independent_components"] if m.get("bbox_center")]
    if hl_centers and tl_centers and dom in ("X", "Z"):
        idx = 0 if dom == "X" else 2
        avg_hl = sum(c[idx] for c in hl_centers) / len(hl_centers)
        avg_tl = sum(c[idx] for c in tl_centers) / len(tl_centers)
        if abs(avg_hl - avg_tl) < 0.05:
            clues["contradictions"].append(
                f"Phares et feux arrière ont presque la même position sur {dom} ({avg_hl:.3f} vs {avg_tl:.3f})."
            )
        else:
            sign = f"-{dom}" if avg_hl < avg_tl else f"+{dom}"
            clues["probable_forward_direction"] = sign
            clues["confidence"] = "moyenne" if not clues["contradictions"] else "faible"
            clues["evidence"].append(
                f"Centroïdes sur {dom} : phares={avg_hl:.3f}, feux arrière={avg_tl:.3f} -> sens avant probable {sign}."
            )
    elif dom in ("X", "Z"):
        clues["evidence"].append("Phares/feux arrière insuffisants pour trancher le sens +/- sur l'axe longitudinal.")

    # Rotations racine
    if root_transforms:
        rot_roots = [t["path"] for t in root_transforms if t.get("has_rotation")]
        if rot_roots:
            clues["evidence"].append(f"Rotation présente sur transform(s) racine : {', '.join(rot_roots[:3])}.")

    return clues


def inspect_animations(stage: Any, display_limit: int = 50) -> Dict[str, Any]:
    animated_attrs: List[Dict[str, Any]] = []
    total_animated_attributes = 0
    total_samples = 0
    min_t: Optional[float] = None
    max_t: Optional[float] = None
    for prim in stage.Traverse():
        for attr in prim.GetAttributes():
            n = int(attr.GetNumTimeSamples())
            if n > 0:
                total_animated_attributes += 1
                total_samples += n
                samples = attr.GetTimeSamples()
                if samples:
                    lo, hi = float(min(samples)), float(max(samples))
                    min_t = lo if min_t is None else min(min_t, lo)
                    max_t = hi if max_t is None else max(max_t, hi)
                if len(animated_attrs) < display_limit:
                    animated_attrs.append(
                        {
                            "path": str(attr.GetPath()),
                            "sample_count": n,
                            "time_range": [float(min(samples)), float(max(samples))] if samples else None,
                        }
                    )
    return {
        "stage_has_authored_time_code_range": bool(stage.HasAuthoredTimeCodeRange()),
        "animated_attribute_count": total_animated_attributes,
        "animated_attributes_display_limit": display_limit,
        "animated_attributes_truncated": total_animated_attributes > len(animated_attrs),
        "total_time_samples": total_samples,
        "time_range": [min_t, max_t] if min_t is not None and max_t is not None else None,
        "animated_attributes": animated_attrs,
        "note": "Une simple plage temporelle de scène (timeCodeRange) ne prouve pas une animation ; seuls les attributs avec timeSamples sont comptés.",
    }


def evaluate_dimension_confidence(
    dims_m: Optional[List[float]],
    up_axis: str,
    parasitic_candidates: Optional[List[Dict[str, Any]]] = None,
) -> Dict[str, Any]:
    if not dims_m:
        return {"level": "indéterminée", "reason": "Boîte englobante non calculable.", "factors": []}
    up_idx = 1 if up_axis.upper() == "Y" else 2
    horiz = [dims_m[i] for i in range(3) if i != up_idx]
    length = max(horiz)
    width = min(horiz)
    height = dims_m[up_idx]
    plausible = (2.5 <= length <= 6.5) and (1.2 <= width <= 2.8) and (0.6 <= height <= 2.4)

    cands = parasitic_candidates or []
    high_c = sum(1 for c in cands if c.get("confidence") == "élevée")
    med_c = sum(1 for c in cands if c.get("confidence") == "moyenne")
    low_c = sum(1 for c in cands if c.get("confidence") == "faible")

    factors = [
        f"plausible_auto={plausible} ({length:.2f}×{width:.2f}×{height:.2f} m)",
        f"parasites_elevés={high_c}, moyens={med_c}, faibles={low_c} (les faibles ne réduisent pas la confiance)",
    ]
    if not plausible:
        return {
            "level": "faible",
            "reason": f"Dimensions hors plage automobile usuelle ({length:.2f}×{width:.2f}×{height:.2f} m).",
            "factors": factors,
        }
    if high_c > 0 or med_c > 0:
        return {
            "level": "moyen",
            "reason": f"Dimensions plausibles ({length:.2f}×{width:.2f}×{height:.2f} m), avec {high_c} parasite(s) élevé(s) et {med_c} moyen(s) à vérifier.",
            "factors": factors,
        }
    return {
        "level": "élevé",
        "reason": f"Dimensions plausibles ({length:.2f}×{width:.2f}×{height:.2f} m), aucun parasite moyen/élevé.",
        "factors": factors,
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
    default_prim_path = str(default_prim.GetPath()) if default_prim and default_prim.IsValid() else None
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
    meshes_outside_default: List[str] = []
    instance_prim_count = 0
    instance_proxy_count = 0

    total_vertices = 0
    total_faces = 0
    total_est_triangles = 0
    arity_totals = {"triangles": 0, "quads": 0, "ngons": 0, "degenerate_faces": 0}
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
        if prim.IsInstance():
            instance_prim_count += 1
        if prim.IsInstanceProxy():
            instance_proxy_count += 1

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
            if depth <= 3 and (tr["local_ops"] or tr["has_rotation"] or tr["has_shear"] or tr["has_negative_scale"]):
                top_level_transforms.append(
                    {
                        "path": path_str,
                        "type": type_name,
                        "depth": depth,
                        "local_ops": tr["local_ops"],
                        "world_translation": tr["world_translation"],
                        "world_scale_axes": tr["world_scale_axes"],
                        "is_non_uniform_scale": tr["is_non_uniform_scale"],
                        "has_negative_scale": tr["has_negative_scale"],
                        "has_shear": tr["has_shear"],
                        "has_rotation": tr["has_rotation"],
                    }
                )

        if prim.IsA(UsdGeom.Mesh):
            if default_prim_path and not is_descendant_of(path_str, default_prim_path):
                meshes_outside_default.append(path_str)

            mesh = UsdGeom.Mesh(prim)
            points = mesh.GetPointsAttr().Get()
            face_counts = mesh.GetFaceVertexCountsAttr().Get()
            v_count = len(points) if points is not None else 0
            f_count = len(face_counts) if face_counts is not None else 0
            tri_info = estimate_triangles_from_face_counts(face_counts)

            total_vertices += v_count
            total_faces += f_count
            total_est_triangles += tri_info["est_triangles_fan"]
            for k in arity_totals:
                arity_totals[k] += tri_info[k]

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
            if uv_names:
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
            entry["est_triangles"] = tri_info["est_triangles_fan"]
            entry["has_normals"] = has_normals
            entry["uv_primvars"] = uv_names
            entry["bound_material"] = bound_mat
            meshes.append(entry)

        hierarchy.append(entry)

    # 4 boîtes englobantes distinctes
    bbox_pseudo_root = compute_prim_bbox(stage.GetPseudoRoot(), bbox_cache)
    bbox_default_prim = compute_prim_bbox(default_prim, bbox_cache) if default_prim and default_prim.IsValid() else None
    bbox_all_meshes = compute_union_bbox([m["bbox"] for m in meshes if m.get("bbox")])

    overall_center_m = (
        [bbox_all_meshes["center"][i] * meters_per_unit for i in range(3)]
        if bbox_all_meshes and meters_per_unit
        else None
    )
    parasitic_candidates = detect_parasitic_candidates(meshes, up_axis, meters_per_unit, overall_center_m)
    # Seuls les parasites de confiance "élevée" sont exclus de la bbox filtrée (jamais faible/moyenne).
    excluded_parasitic_paths = {p["path"] for p in parasitic_candidates if p.get("confidence") == "élevée"}
    bbox_filtered = compute_union_bbox(
        [m["bbox"] for m in meshes if m.get("bbox") and m["path"] not in excluded_parasitic_paths]
    )

    def to_meters(bb: Optional[Dict[str, Any]]) -> Optional[List[float]]:
        if not bb:
            return None
        return [round(bb["size"][i] * meters_per_unit, 4) for i in range(3)]

    axis_idx = 1 if up_axis.upper() == "Y" else 2
    dims_pseudo_m = to_meters(bbox_pseudo_root)
    dims_default_m = to_meters(bbox_default_prim)
    dims_all_meshes_m = to_meters(bbox_all_meshes)
    dims_filtered_m = to_meters(bbox_filtered)
    ground_offset_filtered_m = round(bbox_filtered["min"][axis_idx] * meters_per_unit, 4) if bbox_filtered else None

    materials, referenced_textures, mat_summary = inspect_materials(stage, container_info["textures"])
    automotive_parts = classify_automotive_parts(hierarchy, meters_per_unit)
    wheel_geo_hypotheses = detect_geometric_wheel_hypotheses(meshes, up_axis, meters_per_unit, bbox_filtered or bbox_all_meshes)
    orientation_clues = analyze_orientation_clues(dims_filtered_m or dims_all_meshes_m, up_axis, automotive_parts, top_level_transforms)
    animations = inspect_animations(stage)
    dim_confidence = evaluate_dimension_confidence(
        dims_filtered_m or dims_all_meshes_m, up_axis, parasitic_candidates
    )

    # Anomalies confirmées / probables / vérifications visuelles
    confirmed_anomalies: List[str] = []
    probable_anomalies: List[str] = []
    visual_checks: List[str] = [
        "Confirmer visuellement l'orientation avant réelle (cible AUTODROME : -Z avant, +Y haut, +X droite).",
        "Contrôler peintures/clearcoat, vitres, carbone et normales sous éclairage SceneKit/IBL.",
        "Valider les pivots exacts des moyeux (roues) et la fixité des étriers.",
    ]

    if meshes_outside_default:
        confirmed_anomalies.append(f"{len(meshes_outside_default)} mesh(s) situé(s) en dehors de defaultPrim.")
    if up_axis.upper() != "Y":
        confirmed_anomalies.append(f"upAxis={up_axis} (cible AUTODROME : Y).")
    if abs(meters_per_unit - 1.0) > 1e-4:
        confirmed_anomalies.append(f"metersPerUnit={meters_per_unit} ({'explicite' if mpu_authored else 'défaut'}) — cible : 1.0.")
    if ground_offset_filtered_m is not None and abs(ground_offset_filtered_m) > 0.02:
        confirmed_anomalies.append(f"Bas de géométrie (hors parasites) décalé du sol : {ground_offset_filtered_m:+.4f} m.")
    if mat_summary["broken_texture_references"]:
        confirmed_anomalies.append(f"{len(mat_summary['broken_texture_references'])} référence(s) de texture cassée(s).")
    if mat_summary["textures_1x1"]:
        probable_anomalies.append(f"{len(mat_summary['textures_1x1'])} texture(s) 1×1 (anomalie potentielle à vérifier : peut être intentionnelle).")
    if arity_totals["ngons"] > 0:
        probable_anomalies.append(f"{arity_totals['ngons']:,} n-gon(s) présent(s) : vraie triangulation requise pour compte exact de triangles.")
    if mat_summary["unused_embedded_textures"]:
        probable_anomalies.append(f"{len(mat_summary['unused_embedded_textures'])} texture(s) embarquée(s) inutilisée(s).")
    if parasitic_candidates:
        probable_anomalies.append(f"{len(parasitic_candidates)} objet(s) parasite(s) candidat(s).")
    if orientation_clues["contradictions"]:
        probable_anomalies.extend(orientation_clues["contradictions"])

    return {
        "stage": {
            "up_axis": up_axis,
            "up_axis_authored": up_axis_authored,
            "meters_per_unit": meters_per_unit,
            "meters_per_unit_authored": mpu_authored,
            "default_prim": default_prim_path,
            "meshes_outside_default_prim_count": len(meshes_outside_default),
            "meshes_outside_default_prim": meshes_outside_default[:20],
            "instance_prim_count": instance_prim_count,
            "instance_proxy_count": instance_proxy_count,
            "traversal_exhaustive": instance_prim_count == 0,
            "transform_convention": "Gf.Matrix4d row-major; XformCache.GetLocalToWorldTransform applique les parents une seule fois.",
            "unit_correction_note": "Ne jamais conclure à un redimensionnement sans preuve : distinguer metersPerUnit (métadonnée) d'un bake d'échelle géométrique.",
        },
        "animations": animations,
        "counts": {
            "total_prims": len(hierarchy),
            "max_depth": max_depth,
            "meshes": type_counts.get("Mesh", 0),
            "xforms": type_counts.get("Xform", 0),
            "scopes": type_counts.get("Scope", 0),
            "materials": len(materials),
            "shaders": type_counts.get("Shader", 0),
            "referenced_textures": len(referenced_textures),
            "total_vertices_exact": total_vertices,
            "total_faces_exact": total_faces,
            "total_triangles_fan_estimate": total_est_triangles,
            "requires_true_triangulation": arity_totals["ngons"] > 0,
            "face_arity": arity_totals,
            "meshes_with_normals": has_normals_count,
            "meshes_with_uvs": has_uvs_count,
            "meshes_with_display_color": has_display_color_count,
            "prim_types": dict(type_counts.most_common()),
            "subdivision_schemes": dict(subdiv_schemes),
        },
        "geometry": {
            "bbox_pseudo_root_world": bbox_pseudo_root,
            "bbox_default_prim_world": bbox_default_prim,
            "bbox_all_meshes_world": bbox_all_meshes,
            "bbox_filtered_no_parasites_world": bbox_filtered,
            "dimensions_pseudo_root_meters": dims_pseudo_m,
            "dimensions_default_prim_meters": dims_default_m,
            "dimensions_all_meshes_meters": dims_all_meshes_m,
            "dimensions_filtered_meters": dims_filtered_m,
            "ground_offset_filtered_meters": ground_offset_filtered_m,
            "dimension_confidence": dim_confidence,
            "parasitic_candidates": parasitic_candidates,
            "top_level_transforms": top_level_transforms[:40],
            "top_meshes_by_triangles_estimate": sorted(
                [
                    {
                        "path": m["path"],
                        "name": m["name"],
                        "vertices": m["vertex_count"],
                        "faces": m["face_count"],
                        "est_triangles": m["est_triangles"],
                        "bbox_size": m.get("bbox", {}).get("size"),
                        "material": m.get("bound_material"),
                    }
                    for m in meshes
                ],
                key=lambda x: -x["est_triangles"],
            )[:30],
        },
        "orientation_clues": orientation_clues,
        "automotive_parts": automotive_parts,
        "wheel_geometric_hypotheses": wheel_geo_hypotheses,
        "materials": materials,
        "materials_summary": mat_summary,
        "referenced_textures": referenced_textures,
        "hierarchy": hierarchy,
        "confirmed_anomalies": confirmed_anomalies,
        "probable_anomalies": probable_anomalies,
        "visual_checks_required": visual_checks,
        "limitations": [
            "Aucun rendu 3D réel effectué : orientation, matériaux et pivots restent à confirmer visuellement.",
            "L'estimation de triangulation (fan) est exacte pour les polygones convexes, mais une vraie triangulation est requise en présence de n-gons.",
            "Les heuristiques géométriques sur les roues sont des hypothèses et ne remplacent pas une inspection visuelle.",
        ],
    }


def render_markdown_report(report: Dict[str, Any]) -> str:
    lines: List[str] = []
    lines.append("# AUTODROME — Audit technique fiabilisé des modèles USDZ (v4.1)")
    lines.append("")
    lines.append(f"- Date (UTC) : `{report['generated_at_utc']}`")
    lines.append(f"- Mode d'exécution : `{report['mode']}`")
    lines.append(f"- OpenUSD (`pxr`) : `{report['pxr_version'] or 'INDISPONIBLE'}`")
    lines.append(f"- Modèles : **{len(report['models'])}** (complets={report['summary_counts']['complet']}, partiels={report['summary_counts']['partiel']}, échoués={report['summary_counts']['échoué']})")
    lines.append(f"- Convention cible : `{AUTODROME_TARGET_CONVENTION['root_name']}`, `1 u = 1 m`, `{AUTODROME_TARGET_CONVENTION['up_axis']}` haut, `{AUTODROME_TARGET_CONVENTION['forward_axis']}` avant, `{AUTODROME_TARGET_CONVENTION['right_axis']}` droite.")
    lines.append("")
    lines.append("## Comparatif synthétique")
    lines.append("")
    if report["mode"] == "openusd_full":
        lines.append("| Véhicule | Audit | Taille | Meshes | Faces (exact) | ~Tri (est.) | Dim. filtrées (m) | Conf. | Orient. | Anim. USD |")
        lines.append("| --- | --- | ---: | ---: | ---: | ---: | --- | --- | --- | ---: |")
        for m in report["models"]:
            if not m.get("openusd"):
                lines.append(f"| {m['label']} | `{m['audit_status']}` | — | — | — | — | — | — | — | — |")
                continue
            o = m["openusd"]
            dims = o["geometry"]["dimensions_filtered_meters"] or o["geometry"]["dimensions_all_meshes_meters"]
            ds = f"{dims[0]:.2f}×{dims[1]:.2f}×{dims[2]:.2f}" if dims else "n/d"
            lines.append(
                f"| {m['label']} | `{m['audit_status']}` | {m['container']['file_size_human']} | "
                f"{o['counts']['meshes']} | {o['counts']['total_faces_exact']:,} | "
                f"~{o['counts']['total_triangles_fan_estimate']:,} | {ds} | "
                f"{o['geometry']['dimension_confidence']['level']} | "
                f"{o['orientation_clues']['probable_forward_direction']} ({o['orientation_clues']['confidence']}) | "
                f"{o['animations']['total_time_samples']} |"
            )
    else:
        lines.append("| Véhicule | Audit | Taille | Couche USD | Textures | 1×1 | Illisibles | Collisions nom |")
        lines.append("| --- | --- | ---: | --- | ---: | ---: | ---: | ---: |")
        for m in report["models"]:
            c = m.get("container", {})
            fmt = c["usd_layers"][0]["format"] if c.get("usd_layers") else "?"
            lines.append(
                f"| {m['label']} | `{m['audit_status']}` | {c.get('file_size_human', '—')} | {fmt} | "
                f"{c.get('texture_count', 0)} | {len(c.get('textures_1x1', []))} | "
                f"{len(c.get('unreadable_textures', []))} | {len(c.get('texture_basename_collisions', {}))} |"
            )
    lines.append("")
    for m in report["models"]:
        lines.append(f"## {m['label']} (`{m['audit_status']}`)")
        lines.append("")
        lines.append(f"- Fichier : `{m['path']}` | Licence : **{m['license']}**")
        if m.get("error"):
            lines.append(f"- **Erreur** : `{m['error']}`")
        if m.get("openusd"):
            o = m["openusd"]
            g = o["geometry"]
            st = o["stage"]
            lines.append(f"- `upAxis` : `{st['up_axis']}` ({'explicite' if st['up_axis_authored'] else 'défaut'}) | `metersPerUnit` : `{st['meters_per_unit']}` ({'explicite' if st['meters_per_unit_authored'] else 'défaut'})")
            lines.append(f"- Meshes hors `defaultPrim` : **{st['meshes_outside_default_prim_count']}**")
            lines.append(f"- BBox (m) — pseudo-root : `{g['dimensions_pseudo_root_meters']}` | defaultPrim : `{g['dimensions_default_prim_meters']}` | tous meshes : `{g['dimensions_all_meshes_meters']}` | hors parasites : `{g['dimensions_filtered_meters']}`")
            ori = o["orientation_clues"]
            lines.append(f"- Orientation : axe=`{ori['dominant_longitudinal_axis']}`, avant probable=`{ori['probable_forward_direction']}` (confiance `{ori['confidence']}`, visuellement confirmée: `non`)")
            lines.append(f"- Animations USD : `{o['animations']['total_time_samples']}` timeSamples (`{o['animations']['time_range']}`)")
            lines.append(f"- Roues indépendantes (noms) : `{o['automotive_parts']['wheels']['independent_component_count']}` (pivots exploitables : `{o['automotive_parts']['wheels']['pivot_usable_count']}`) | hypothèses géométriques : `{len(o['wheel_geometric_hypotheses'])}`")
            lines.append(f"- Textures cassées : `{len(o['materials_summary']['broken_texture_references'])}` | inutilisées : `{len(o['materials_summary']['unused_embedded_textures'])}` | 1×1 : `{len(o['materials_summary']['textures_1x1'])}`")
        lines.append("")
    return "\n".join(lines).rstrip() + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description="Audit technique fiabilisé (v4.1) des modèles USDZ d'AUTODROME.")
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

    summary_counts = {"complet": 0, "partiel": 0, "échoué": 0}
    report: Dict[str, Any] = {
        "schema_version": "4.1",
        "generated_at_utc": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
        "mode": "container_only" if args.container_only else "openusd_full",
        "pxr_version": pxr_version,
        "has_pil": HAS_PIL,
        "target_convention": AUTODROME_TARGET_CONVENTION,
        "excluded_non_commercial_models": EXCLUDED_NC_MODELS,
        "models": [],
        "summary_counts": summary_counts,
        "failed_models_count": 0,
    }

    for spec in TARGET_MODELS:
        model_path = repo_root / spec["path"]
        entry: Dict[str, Any] = dict(spec)
        if not model_path.is_file():
            entry["audit_status"] = "échoué"
            entry["error"] = f"Fichier introuvable : {spec['path']}"
            summary_counts["échoué"] += 1
            report["models"].append(entry)
            continue

        container = inspect_container(model_path)
        entry["container"] = container
        if container["container_errors"]:
            entry["audit_status"] = "échoué"
            entry["error"] = " ; ".join(container["container_errors"])
            summary_counts["échoué"] += 1
            report["models"].append(entry)
            continue

        if args.container_only:
            entry["audit_status"] = "partiel" if container["unreadable_textures"] else "complet"
            summary_counts[entry["audit_status"]] += 1
            report["models"].append(entry)
            continue

        try:
            ousd = inspect_stage_pxr(model_path, container)
            entry["openusd"] = ousd
            is_partial = bool(container["unreadable_textures"] or ousd["materials_summary"]["broken_texture_references"])
            entry["audit_status"] = "partiel" if is_partial else "complet"
        except Exception as exc:
            entry["audit_status"] = "échoué"
            entry["error"] = f"Échec analyse OpenUSD : {type(exc).__name__}: {exc}"
        summary_counts[entry["audit_status"]] += 1
        report["models"].append(entry)

    report["failed_models_count"] = summary_counts["échoué"]
    json_path = out_dir / "AUDIT_USDZ.json"
    md_path = out_dir / "AUDIT_USDZ.md"
    json_path.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    md_path.write_text(render_markdown_report(report), encoding="utf-8")

    print(
        f"Audit v4.1 terminé ({report['mode']}) — complets={summary_counts['complet']}, "
        f"partiels={summary_counts['partiel']}, échoués={summary_counts['échoué']}."
    )
    return 1 if summary_counts["échoué"] > 0 else 0


if __name__ == "__main__":
    raise SystemExit(main())
