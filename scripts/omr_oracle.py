#!/usr/bin/env python3
"""
Reference Python OMR Oracle implementing Stages 1-9 for `nri_160.json`.

Usage:
  python scripts/omr_oracle.py <image_or_folder> [--json out.json]

Runs the exact same algorithm as `lib/omr/` so Dart and Python outputs can be
diffed question-by-question.
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path
from typing import Any

import cv2
import numpy as np


def load_template(template_path: Path | None = None) -> dict[str, Any]:
    if template_path is None:
        template_path = Path(__file__).resolve().parents[1] / "lib" / "omr" / "template" / "nri_160.json"
    return json.loads(template_path.read_text(encoding="utf-8"))


def order_quad_corners(pts: np.ndarray, enforce_portrait: bool = True) -> np.ndarray:
    cx, cy = np.mean(pts, axis=0)
    angles = np.arctan2(pts[:, 1] - cy, pts[:, 0] - cx)
    sorted_pts = pts[np.argsort(angles)]
    sums = sorted_pts[:, 0] + sorted_pts[:, 1]
    start_idx = int(np.argmin(sums))
    ordered = np.roll(sorted_pts, -start_idx, axis=0).astype(np.float32)

    if enforce_portrait:
        horiz = np.linalg.norm(ordered[0] - ordered[1]) + np.linalg.norm(ordered[2] - ordered[3])
        vert = np.linalg.norm(ordered[1] - ordered[2]) + np.linalg.norm(ordered[3] - ordered[0])
        if horiz > vert * 1.05:
            ordered = np.array([ordered[3], ordered[0], ordered[1], ordered[2]], dtype=np.float32)
    return ordered


def _point_in_convex_quad(pt: tuple[float, float], quad: np.ndarray) -> bool:
    sign = 0
    for i in range(4):
        a = quad[i]
        b = quad[(i + 1) % 4]
        cross = float((b[0] - a[0]) * (pt[1] - a[1]) - (b[1] - a[1]) * (pt[0] - a[0]))
        if abs(cross) < 1e-6:
            continue
        s = 1 if cross > 0 else -1
        if sign == 0:
            sign = s
        elif sign != s:
            return False
    return True


def quad_area(pts: np.ndarray) -> float:
    x = pts[:, 0]
    y = pts[:, 1]
    return float(0.5 * abs(np.dot(x, np.roll(y, -1)) - np.dot(y, np.roll(x, -1))))


def _extract_quads_from_binary(
    binary: np.ndarray,
    contour_mode: int,
    is_outer_pass: bool,
    img_w: int,
    img_h: int,
    det_scale: float,
    tmpl: dict[str, Any],
    min_area_ratio: float,
    aspect_tol: float,
    max_skew: float,
    min_src_bubble_px: float,
) -> tuple[list[tuple[float, np.ndarray, float, bool]], str, dict[str, float]]:
    contours, _ = cv2.findContours(binary, contour_mode, cv2.CHAIN_APPROX_SIMPLE)
    border = tmpl["border"]
    b_w = border["right"] - border["left"]
    b_h = border["bottom"] - border["top"]
    target_aspect = b_w / b_h
    img_area = float(img_w * img_h)
    inv_scale = 1.0 / det_scale

    valid: list[tuple[float, np.ndarray, float, bool, bool]] = []
    upright_quads: list[tuple[np.ndarray, float]] = []
    nearest_msg = "No OMR page border found"
    best_meta = {"areaRatio": 0.0, "sourceBubblePx": 0.0}

    for c in contours:
        det_area = cv2.contourArea(c)
        rough_ratio = (det_area * inv_scale * inv_scale) / img_area
        if rough_ratio < 0.12 or rough_ratio > 0.96:
            continue
        peri = cv2.arcLength(c, True)
        approx = None
        for eps in (0.02, 0.03, 0.015, 0.04):
            cand = cv2.approxPolyDP(c, eps * peri, True)
            if len(cand) == 4 and cv2.isContourConvex(cand):
                approx = cand.reshape(4, 2).astype(np.float32) * inv_scale
                break
        if approx is None:
            continue

        raw_ordered = order_quad_corners(approx, enforce_portrait=False)
        horiz_raw = float(np.linalg.norm(raw_ordered[0] - raw_ordered[1]) + np.linalg.norm(raw_ordered[2] - raw_ordered[3]))
        vert_raw = float(np.linalg.norm(raw_ordered[1] - raw_ordered[2]) + np.linalg.norm(raw_ordered[3] - raw_ordered[0]))
        rot90 = horiz_raw > vert_raw * 1.05
        ordered = np.array([raw_ordered[3], raw_ordered[0], raw_ordered[1], raw_ordered[2]], dtype=np.float32) if rot90 else raw_ordered
        area = quad_area(ordered)
        area_ratio = area / img_area
        if not rot90 and area_ratio >= 0.35:
            upright_quads.append((ordered, area_ratio))

        top_len = float(np.linalg.norm(ordered[0] - ordered[1]))
        right_len = float(np.linalg.norm(ordered[1] - ordered[2]))
        bot_len = float(np.linalg.norm(ordered[2] - ordered[3]))
        left_len = float(np.linalg.norm(ordered[3] - ordered[0]))
        if min(top_len, bot_len, left_len, right_len) < 40.0:
            continue

        aspect = ((top_len + bot_len) * 0.5) / ((left_len + right_len) * 0.5)
        aspect_err = abs(aspect - target_aspect) / target_aspect
        h_skew = max(top_len / bot_len, bot_len / top_len)
        v_skew = max(left_len / right_len, right_len / left_len)

        visible = bool(
            np.all(ordered[:, 0] >= 2.0)
            and np.all(ordered[:, 1] >= 2.0)
            and np.all(ordered[:, 0] <= img_w - 3.0)
            and np.all(ordered[:, 1] <= img_h - 3.0)
        )
        src_scale = min(min(top_len, bot_len) / b_w, min(left_len, right_len) / b_h)
        est_bubble_px = src_scale * (tmpl["bubbleRadius"] * 2.0)

        if area_ratio < 0.90 and aspect_err <= 0.40 and area_ratio > best_meta["areaRatio"]:
            best_meta = {"areaRatio": area_ratio, "sourceBubblePx": est_bubble_px}

        if not visible:
            nearest_msg = "Page border is cut off"
            continue
        if area_ratio < min_area_ratio:
            nearest_msg = "Move closer so the sheet fills more of the frame"
            continue
        if aspect_err > aspect_tol:
            nearest_msg = "Hold camera flat above the sheet"
            continue
        if max(h_skew, v_skew) > max_skew:
            nearest_msg = "Too much perspective tilt"
            continue
        if est_bubble_px < min_src_bubble_px:
            nearest_msg = "Sheet resolution too low"
            continue

        valid.append((area_ratio, ordered, est_bubble_px, is_outer_pass, rot90))
    return valid, upright_quads, nearest_msg, best_meta


def detect_page(
    gray: np.ndarray,
    tmpl: dict[str, Any],
    min_area_ratio: float = 0.40,
    aspect_tol: float = 0.22,
    max_skew: float = 1.65,
    min_src_bubble_px: float = 9.0,
) -> tuple[bool, list[tuple[np.ndarray, bool]], str, dict[str, float]]:
    img_h, img_w = gray.shape[:2]
    max_dim = max(img_w, img_h)
    det_scale = 1000.0 / max_dim if max_dim > 1000 else 1.0
    work = (
        cv2.resize(gray, (max(64, int(round(img_w * det_scale))), max(64, int(round(img_h * det_scale)))), interpolation=cv2.INTER_AREA)
        if det_scale < 1.0
        else gray
    )
    det_h, det_w = work.shape[:2]
    block_size = int(np.clip(round(min(det_w, det_h) / 20.0), 21, 75)) | 1

    blurred = cv2.GaussianBlur(work, (5, 5), 1.2)
    binary = cv2.adaptiveThreshold(
        blurred, 255, cv2.ADAPTIVE_THRESH_GAUSSIAN_C, cv2.THRESH_BINARY_INV, block_size, 9.0
    )
    kernel5 = cv2.getStructuringElement(cv2.MORPH_RECT, (5, 5))
    closed = cv2.morphologyEx(binary, cv2.MORPH_CLOSE, kernel5)

    valid_a, up_a, msg_a, meta_a = _extract_quads_from_binary(
        closed, cv2.RETR_LIST, False, img_w, img_h, det_scale, tmpl, min_area_ratio, aspect_tol, max_skew, min_src_bubble_px
    )

    _, otsu = cv2.threshold(blurred, 0, 255, cv2.THRESH_BINARY + cv2.THRESH_OTSU)
    kernel7 = cv2.getStructuringElement(cv2.MORPH_RECT, (7, 7))
    otsu7 = cv2.morphologyEx(otsu, cv2.MORPH_OPEN, kernel7)
    valid_b7, up_b7, msg_b7, meta_b7 = _extract_quads_from_binary(
        otsu7, cv2.RETR_EXTERNAL, True, img_w, img_h, det_scale, tmpl, min_area_ratio, aspect_tol, max_skew, min_src_bubble_px
    )
    kernel3 = cv2.getStructuringElement(cv2.MORPH_RECT, (3, 3))
    otsu3 = cv2.morphologyEx(otsu, cv2.MORPH_OPEN, kernel3)
    valid_b3, up_b3, msg_b3, meta_b3 = _extract_quads_from_binary(
        otsu3, cv2.RETR_EXTERNAL, True, img_w, img_h, det_scale, tmpl, min_area_ratio, aspect_tol, max_skew, min_src_bubble_px
    )

    valid = valid_a + valid_b7 + valid_b3
    upright_quads = up_a + up_b7 + up_b3
    nearest_msg = msg_a
    best_meta = meta_a
    for m_i, msg_i in ((meta_b7, msg_b7), (meta_b3, msg_b3)):
        if m_i["areaRatio"] > best_meta["areaRatio"]:
            best_meta = m_i
            nearest_msg = msg_i

    if not valid:
        bin_soft = cv2.adaptiveThreshold(
            blurred, 255, cv2.ADAPTIVE_THRESH_GAUSSIAN_C, cv2.THRESH_BINARY_INV, block_size, 5.0
        )
        closed_soft = cv2.morphologyEx(bin_soft, cv2.MORPH_CLOSE, kernel5)
        valid_c, up_c, msg_c, meta_c = _extract_quads_from_binary(
            closed_soft, cv2.RETR_LIST, False, img_w, img_h, det_scale, tmpl, min_area_ratio, aspect_tol, max_skew, min_src_bubble_px
        )
        valid = valid_c
        upright_quads.extend(up_c)
        if meta_c["areaRatio"] > best_meta["areaRatio"]:
            best_meta = meta_c
            nearest_msg = msg_c

    filtered_valid: list[tuple[float, np.ndarray, float, bool]] = []
    for area_r, ord_q, est_b, is_out, rot90 in valid:
        if rot90:
            cxy = (float(np.mean(ord_q[:, 0])), float(np.mean(ord_q[:, 1])))
            if any(oa > area_r / 0.88 and _point_in_convex_quad(cxy, oq) for oq, oa in upright_quads):
                nearest_msg = "Hold camera flat above the sheet"
                continue
        filtered_valid.append((area_r, ord_q, est_b, is_out))
    valid = filtered_valid

    if not valid:
        return False, [], nearest_msg, best_meta

    valid.sort(key=lambda t: t[0], reverse=True)
    distinct: list[tuple[float, np.ndarray, float, bool]] = []
    outer_variants = 0
    for cand in valid:
        matched_idx = -1
        matched_dist = 1e9
        for i, kept in enumerate(distinct):
            ratio = min(cand[0], kept[0]) / max(cand[0], kept[0])
            dist = float(np.max(np.linalg.norm(cand[1] - kept[1], axis=1)))
            if ratio > 0.92 and dist < min(img_w, img_h) * 0.04:
                matched_idx = i
                matched_dist = dist
                break
        if matched_idx < 0:
            if cand[3]:
                outer_variants += 1
            distinct.append(cand)
        elif cand[3] and not distinct[matched_idx][3]:
            distinct[matched_idx] = cand
            outer_variants += 1
        elif cand[3] and distinct[matched_idx][3] and matched_dist >= 0.75 and outer_variants < 2:
            distinct.append(cand)
            outer_variants += 1

    if len(distinct) >= 2:
        outer = distinct[0]
        for i in range(1, len(distinct)):
            ratio = distinct[i][0] / outer[0]
            if not distinct[i][3] and 0.72 <= ratio <= 0.93:
                distinct[0], distinct[i] = distinct[i], outer
                break

    return True, [(d[1], d[3]) for d in distinct[:4]], "OK", {
        "areaRatio": distinct[0][0],
        "sourceBubblePx": distinct[0][2],
    }


def _row_line_coverage(gray: np.ndarray, y: int, x0: int, x1: int, bg_off: int) -> float:
    cols = np.linspace(x0, x1 - 1, num=min(240, max(1, x1 - x0)), dtype=np.int32)
    v = gray[y, cols].astype(np.int32)
    bg = np.maximum(gray[y - bg_off, cols], gray[y + bg_off, cols]).astype(np.int32)
    hits = (bg > 40) & ((bg - v >= 20) | (v < bg * 0.86))
    return float(np.mean(hits))


def score_rule_lines(warped: np.ndarray, tmpl: dict[str, Any], tol_canon: float = 2.5) -> float:
    s = tmpl["defaultScale"]
    h, w = warped.shape[:2]
    b = tmpl["border"]
    x0 = int(np.clip(round((b["left"] + 12.0) * s), 0, w - 2))
    x1 = int(np.clip(round((b["right"] - 12.0) * s), x0 + 1, w))
    bg_off = max(4, int(round(4.5 * s)))
    band = max(2, int(round(tol_canon * s)))
    scores = []
    for cy in tmpl["verificationRuleLinesY"]:
        y_exp = int(round(cy * s))
        y_min = max(bg_off, y_exp - band)
        y_max = min(h - 1 - bg_off, y_exp + band)
        scores.append(max(_row_line_coverage(warped, y, x0, x1, bg_off) for y in range(y_min, y_max + 1)))
    return float(np.mean(scores)) if scores else 0.0


def verify_alignment(warped: np.ndarray, tmpl: dict[str, Any], tol_canon: float = 2.5) -> tuple[bool, float]:
    s = tmpl["defaultScale"]
    h, w = warped.shape[:2]
    b = tmpl["border"]
    x0 = int(np.clip(round((b["left"] + 12.0) * s), 0, w - 2))
    x1 = int(np.clip(round((b["right"] - 12.0) * s), x0 + 1, w))
    search_px = max(3, int(round(12.0 * s)))
    bg_off = max(4, int(round(4.5 * s)))

    max_off = 0.0
    all_ok = True
    for cy in tmpl["verificationRuleLinesY"]:
        y_exp = cy * s
        y_min = max(bg_off, int(round(y_exp)) - search_px)
        y_max = min(h - 1 - bg_off, int(round(y_exp)) + search_px)
        prof = [_row_line_coverage(warped, y, x0, x1, bg_off) for y in range(y_min, y_max + 1)]
        best_smooth = -1.0
        best_cov = 0.0
        best_y = int(round(y_exp))
        for i in range(len(prof)):
            p = prof[i - 1] if i > 0 else prof[i]
            n = prof[i + 1] if i + 1 < len(prof) else prof[i]
            sm = (p + 2.0 * prof[i] + n) * 0.25
            if sm > best_smooth:
                best_smooth = sm
                best_cov = max(prof[i], p, n)
                best_y = y_min + i
        off = abs(best_y - y_exp) / s
        max_off = max(max_off, off)
        if best_cov < 0.45 or off > tol_canon:
            all_ok = False
    return all_ok, max_off


def _black_ink_density(gray: np.ndarray, rect: dict[str, float], scale: float) -> float:
    h, w = gray.shape[:2]
    x0 = int(np.clip(round(rect["left"] * scale), 0, w - 1))
    y0 = int(np.clip(round(rect["top"] * scale), 0, h - 1))
    x1 = int(np.clip(round((rect["left"] + rect["width"]) * scale), x0 + 1, w))
    y1 = int(np.clip(round((rect["top"] + rect["height"]) * scale), y0 + 1, h))
    step = max(1, (x1 - x0) // 80)
    patch = gray[y0:y1:step, x0:x1:step]
    if patch.size == 0:
        return 0.0
    cutoff = min(130.0, float(np.max(patch)) * 0.58)
    return float(np.mean(patch < cutoff))


def _find_border_edge_h(gray: np.ndarray, exp_y: float, x0: int, x1: int, search_px: int, bg_off: int) -> float | None:
    h = gray.shape[0]
    y_min = max(bg_off, int(round(exp_y)) - search_px)
    y_max = min(h - 1 - bg_off, int(round(exp_y)) + search_px)
    if x1 <= x0 or y_max < y_min:
        return None
    cols = np.linspace(x0, x1 - 1, num=min(180, x1 - x0), dtype=np.int32)
    best_y, best_score, best_cov = -1, 0.0, 0.0
    for y in range(y_min, y_max + 1):
        v = gray[y, cols].astype(np.float32)
        bg_a = gray[y - bg_off, cols].astype(np.float32)
        bg_b = gray[y + bg_off, cols].astype(np.float32)
        local_bg = (bg_a + bg_b) * 0.5
        mask = (bg_a > 60) & (bg_b > 60) & ((local_bg - v >= 7.0) | (v < local_bg * 0.955))
        cov = float(np.mean(mask))
        if cov < 0.55:
            continue
        q_covs = [float(np.mean(part)) for part in np.array_split(mask, 4) if len(part) > 0]
        if min(q_covs) < 0.35:
            continue
        score = cov + float(np.mean(np.where(mask, local_bg - v, 0.0))) * 0.01
        if score > best_score:
            best_score, best_cov, best_y = score, cov, y
    return float(best_y) if best_y >= 0 and best_cov >= 0.55 else None


def _find_border_edge_v(gray: np.ndarray, exp_x: float, y0: int, y1: int, search_px: int, bg_off: int) -> float | None:
    w = gray.shape[1]
    x_min = max(bg_off, int(round(exp_x)) - search_px)
    x_max = min(w - 1 - bg_off, int(round(exp_x)) + search_px)
    if y1 <= y0 or x_max < x_min:
        return None
    rows = np.linspace(y0, y1 - 1, num=min(180, y1 - y0), dtype=np.int32)
    best_x, best_score, best_cov = -1, 0.0, 0.0
    for x in range(x_min, x_max + 1):
        v = gray[rows, x].astype(np.float32)
        bg_a = gray[rows, x - bg_off].astype(np.float32)
        bg_b = gray[rows, x + bg_off].astype(np.float32)
        local_bg = (bg_a + bg_b) * 0.5
        mask = (bg_a > 60) & (bg_b > 60) & ((local_bg - v >= 7.0) | (v < local_bg * 0.955))
        cov = float(np.mean(mask))
        if cov < 0.55:
            continue
        q_covs = [float(np.mean(part)) for part in np.array_split(mask, 4) if len(part) > 0]
        if min(q_covs) < 0.35:
            continue
        score = cov + float(np.mean(np.where(mask, local_bg - v, 0.0))) * 0.01
        if score > best_score:
            best_score, best_cov, best_x = score, cov, x
    return float(best_x) if best_x >= 0 and best_cov >= 0.55 else None


def _snap_inner_printed_border(warped: np.ndarray, tmpl: dict[str, Any]) -> np.ndarray | None:
    s = tmpl["defaultScale"]
    b = tmpl["border"]
    h, w = warped.shape[:2]
    sp = max(4, int(round(9.0 * s)))
    bo = max(4, int(round(4.5 * s)))
    top = _find_border_edge_h(warped, b["top"] * s, int((b["left"] + 35) * s), int((b["right"] - 35) * s), sp, bo)
    bot = _find_border_edge_h(warped, b["bottom"] * s, int((b["left"] + 35) * s), int((b["right"] - 35) * s), sp, bo)
    left = _find_border_edge_v(warped, b["left"] * s, int((b["top"] + 35) * s), int((b["bottom"] - 35) * s), sp, bo)
    right = _find_border_edge_v(warped, b["right"] * s, int((b["top"] + 35) * s), int((b["bottom"] - 35) * s), sp, bo)
    exp_w, exp_h = (b["right"] - b["left"]) * s, (b["bottom"] - b["top"]) * s
    snap_y = top is not None and bot is not None and abs((bot - top) - exp_h) <= exp_h * 0.05
    snap_x = left is not None and right is not None and abs((right - left) - exp_w) <= exp_w * 0.05
    if not snap_y and not snap_x:
        return None
    sl = left if snap_x else b["left"] * s
    sr = right if snap_x else b["right"] * s
    st = top if snap_y else b["top"] * s
    sb = bot if snap_y else b["bottom"] * s
    src = np.array([[sl, st], [sr, st], [sr, sb], [sl, sb]], dtype=np.float32)
    dst = np.array(
        [[b["left"] * s, b["top"] * s], [b["right"] * s, b["top"] * s], [b["right"] * s, b["bottom"] * s], [b["left"] * s, b["bottom"] * s]],
        dtype=np.float32,
    )
    return cv2.warpPerspective(warped, cv2.getPerspectiveTransform(src, dst), (w, h), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)


def _snap_by_rule_lines_if_valid(warped: np.ndarray, tmpl: dict[str, Any]) -> np.ndarray | None:
    lines_y = tmpl["verificationRuleLinesY"]
    if len(lines_y) < 3:
        return None
    s = tmpl["defaultScale"]
    h, w = warped.shape[:2]
    b = tmpl["border"]
    x0 = max(0, min(w - 2, int(round((b["left"] + 12.0) * s))))
    x1 = max(x0 + 1, min(w, int(round((b["right"] - 12.0) * s))))
    search_px = max(3, int(round(5.5 * s)))
    bg_off = max(4, int(round(4.5 * s)))

    pts = []
    max_off = 0.0
    for cy in lines_y:
        y_exp = cy * s
        y_min = max(bg_off, int(round(y_exp)) - search_px)
        y_max = min(h - 1 - bg_off, int(round(y_exp)) + search_px)
        prof = [_row_line_coverage(warped, y, x0, x1, bg_off) for y in range(y_min, y_max + 1)]
        best_sm, best_cov, best_y = -1.0, 0.0, int(round(y_exp))
        for i in range(len(prof)):
            p = prof[i - 1] if i > 0 else prof[i]
            n = prof[i + 1] if i + 1 < len(prof) else prof[i]
            sm = (p + 2.0 * prof[i] + n) * 0.25
            if sm > best_sm:
                best_sm = sm
                best_cov = max(prof[i], p, n)
                best_y = y_min + i
        off = abs(best_y - y_exp) / s
        max_off = max(max_off, off)
        if best_cov < 0.65 or off > 5.5:
            return None
        pts.append((y_exp, float(best_y)))
    if max_off <= 0.35:
        return None
    xs = np.array([p[0] for p in pts], dtype=np.float64)
    ys = np.array([p[1] for p in pts], dtype=np.float64)
    mx, my = float(np.mean(xs)), float(np.mean(ys))
    sxx = float(np.sum((xs - mx) ** 2))
    if sxx < 1.0:
        return None
    slope = float(np.sum((xs - mx) * (ys - my)) / sxx)
    intercept = my - slope * mx
    if abs(slope - 1.0) > 0.025:
        return None
    if abs((slope * (h * 0.5) + intercept) - (h * 0.5)) / s > 5.0:
        return None
    if np.max(np.abs(ys - (slope * xs + intercept))) / s > 1.0:
        return None
    src = np.float32([[0.0, intercept], [float(w), intercept], [float(w), slope * h + intercept], [0.0, slope * h + intercept]])
    dst = np.float32([[0.0, 0.0], [float(w), 0.0], [float(w), float(h)], [0.0, float(h)]])
    return cv2.warpPerspective(warped, cv2.getPerspectiveTransform(src, dst), (w, h), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)


def warp_and_orient(gray: np.ndarray, corners: np.ndarray, tmpl: dict[str, Any], map_outer_paper: bool = False) -> tuple[np.ndarray, bool]:
    s = tmpl["defaultScale"]
    dst_w = int(round(tmpl["canonicalWidth"] * s))
    dst_h = int(round(tmpl["canonicalHeight"] * s))
    b = tmpl["border"]
    if map_outer_paper:
        bw = b["right"] - b["left"]
        bh = b["bottom"] - b["top"]
        bl = b["left"] - bw * (10.0 / 190.0)
        bt = b["top"] - bh * (10.0 / 276.0)
        br = b["right"] + bw * (10.0 / 190.0)
        bb = b["bottom"] + bh * (11.0 / 276.0)
    else:
        bl, bt, br, bb = b["left"], b["top"], b["right"], b["bottom"]
    dst_pts = np.array([[bl * s, bt * s], [br * s, bt * s], [br * s, bb * s], [bl * s, bb * s]], dtype=np.float32)
    H = cv2.getPerspectiveTransform(corners, dst_pts)
    w0 = cv2.warpPerspective(gray, H, (dst_w, dst_h), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
    w180 = cv2.rotate(w0, cv2.ROTATE_180)

    sc0 = (
        _black_ink_density(w0, tmpl["headerTextRect"], s) * 1.5
        + _black_ink_density(w0, tmpl["codeRect"], s) * 2.5
        + score_rule_lines(w0, tmpl) * 2.0
    )
    sc180 = (
        _black_ink_density(w180, tmpl["headerTextRect"], s) * 1.5
        + _black_ink_density(w180, tmpl["codeRect"], s) * 2.5
        + score_rule_lines(w180, tmpl) * 2.0
    )
    chosen, rot180 = (w180, True) if sc180 > sc0 else (w0, False)
    if map_outer_paper:
        snapped = _snap_inner_printed_border(chosen, tmpl)
        if snapped is None:
            snapped = _snap_by_rule_lines_if_valid(chosen, tmpl)
        if snapped is not None:
            return snapped, rot180
    return chosen, rot180


def correct_illumination(warped: np.ndarray, tmpl: dict[str, Any]) -> np.ndarray:
    h, w = warped.shape[:2]
    s = tmpl["defaultScale"]
    r = tmpl["bubbleRadius"] * s
    k_size = int(np.clip(round((2.0 * r / 4.0) * 1.6), 9, 31)) | 1
    small = cv2.resize(warped, (max(64, w // 4), max(64, h // 4)), interpolation=cv2.INTER_AREA)
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k_size, k_size))
    closed = cv2.morphologyEx(small, cv2.MORPH_CLOSE, kernel)
    blurred_bg = cv2.GaussianBlur(closed, (21, 21), 0)
    full_bg = cv2.resize(blurred_bg, (w, h), interpolation=cv2.INTER_LINEAR)
    clamped_bg = np.maximum(full_bg, 25)
    return cv2.divide(warped, clamped_bg, scale=255.0)


def _ring_disc_templates(half_size: int, r: float) -> tuple[np.ndarray, np.ndarray]:
    sz = half_size * 2 + 1
    yy, xx = np.mgrid[0:sz, 0:sz]
    dist = np.sqrt((xx - half_size) ** 2 + (yy - half_size) ** 2)
    ring = np.full((sz, sz), 255, dtype=np.uint8)
    ring[dist < r - 1.6] = 240
    ring[np.abs(dist - r) <= 1.6] = 100
    disc = np.where(dist <= r * 0.96, 45, 255).astype(np.uint8)
    return ring, disc


def refine_block_centers(corrected: np.ndarray, tmpl: dict[str, Any]) -> dict[int, list[tuple[float, float]]]:
    s = tmpl["defaultScale"]
    r = tmpl["bubbleRadius"] * s
    h, w = corrected.shape[:2]
    search_px = max(3, int(round(5.0 * s)))
    templ_half = max(5, int(round(r + 3.0)))
    ring_t, disc_t = _ring_disc_templates(templ_half, r)
    row_ys = tmpl["rowYs"]
    refined: dict[int, list[tuple[float, float]]] = {}

    for block in tmpl["blocks"]:
        src_pts: list[list[float]] = []
        dst_pts: list[list[float]] = []
        opt_xs = block["optionXs"]
        first_q = block["firstQuestion"]
        row_count = block["rowCount"]

        for ri in range(row_count):
            ey = row_ys[ri] * s
            for ox in opt_xs:
                ex = ox * s
                roi_half = templ_half + search_px
                rx0 = max(0, int(round(ex)) - roi_half)
                ry0 = max(0, int(round(ey)) - roi_half)
                rx1 = min(w, int(round(ex)) + roi_half + 1)
                ry1 = min(h, int(round(ey)) + roi_half + 1)
                roi = corrected[ry0:ry1, rx0:rx1]
                if roi.shape[1] < ring_t.shape[1] or roi.shape[0] < ring_t.shape[0]:
                    continue
                _, max_r, _, loc_r = cv2.minMaxLoc(cv2.matchTemplate(roi, ring_t, cv2.TM_CCOEFF_NORMED))
                _, max_d, _, loc_d = cv2.minMaxLoc(cv2.matchTemplate(roi, disc_t, cv2.TM_CCOEFF_NORMED))
                score, loc = (max_d, loc_d) if max_d > max_r else (max_r, loc_r)
                if score >= 0.35:
                    fx = float(rx0 + loc[0] + templ_half)
                    fy = float(ry0 + loc[1] + templ_half)
                    if abs(fx - ex) <= search_px + 0.5 and abs(fy - ey) <= search_px + 0.5:
                        src_pts.append([ex, ey])
                        dst_pts.append([fx, fy])

        affine = None
        if len(src_pts) >= 6:
            aff, inliers = cv2.estimateAffinePartial2D(
                np.array(src_pts, dtype=np.float32),
                np.array(dst_pts, dtype=np.float32),
                method=cv2.RANSAC,
                ransacReprojThreshold=max(2.0, 1.8 * s),
            )
            if aff is not None and inliers is not None:
                inl_count = int(np.count_nonzero(inliers))
                a, b, tx = aff[0]
                c, d, ty = aff[1]
                scale_est = math.hypot(a, c)
                rot_deg = abs(math.degrees(math.atan2(c, a)))
                if inl_count >= 6 and inl_count >= len(src_pts) // 4 and 0.93 <= scale_est <= 1.07 and rot_deg <= 5.0:
                    affine = aff

        for ri in range(row_count):
            q = first_q + ri
            ey = row_ys[ri] * s
            pts = []
            for ox in opt_xs:
                ex = ox * s
                if affine is not None:
                    nx = float(affine[0, 0] * ex + affine[0, 1] * ey + affine[0, 2])
                    ny = float(affine[1, 0] * ex + affine[1, 1] * ey + affine[1, 2])
                    pts.append((nx, ny))
                else:
                    pts.append((ex, ey))
            refined[q] = pts
    return refined


def compute_sheet_thresholds(covs: list[float], min_sep: float = 0.35) -> dict[str, Any]:
    arr = np.array(covs, dtype=np.float64)
    mu0 = float(np.min(arr))
    mu1 = float(np.max(arr))
    if mu1 - mu0 > 1e-6:
        for _ in range(30):
            mask0 = np.abs(arr - mu0) <= np.abs(arr - mu1)
            nmu0 = float(np.mean(arr[mask0])) if np.any(mask0) else mu0
            nmu1 = float(np.mean(arr[~mask0])) if np.any(~mask0) else mu1
            if abs(nmu0 - mu0) < 1e-6 and abs(nmu1 - mu1) < 1e-6:
                mu0, mu1 = nmu0, nmu1
                break
            mu0, mu1 = nmu0, nmu1
    if mu0 > mu1:
        mu0, mu1 = mu1, mu0
    sep = max(0.0, mu1 - mu0)
    return {
        "mu0": mu0,
        "mu1": mu1,
        "emptyT": mu0 + 0.25 * sep,
        "filledT": mu0 + 0.60 * sep,
        "quality": sep,
        "isReadable": sep >= min_sep,
    }


def decide(q: int, cov: list[float], empty_t: float, filled_t: float) -> dict[str, Any]:
    order = sorted(range(len(cov)), key=lambda i: cov[i], reverse=True)
    top = cov[order[0]]
    second = cov[order[1]]
    filled_indices = [i for i in order if cov[i] >= filled_t]
    if top < empty_t:
        return {"q": q, "status": "blank", "choice": None, "confidence": max(0.0, min(1.0, 1.0 - top)), "coverages": cov}
    if len(filled_indices) >= 2:
        return {"q": q, "status": "multiple", "choice": None, "confidence": second, "coverages": cov}
    if top >= filled_t and second <= empty_t:
        return {"q": q, "status": "marked", "choice": order[0], "confidence": top - second, "coverages": cov}
    return {"q": q, "status": "ambiguous", "choice": order[0], "confidence": top - second, "coverages": cov}


def measure_blur_variance(warped: np.ndarray, tmpl: dict[str, Any]) -> float:
    cw, ch = int(tmpl["canonicalWidth"]), int(tmpl["canonicalHeight"])
    canon = cv2.resize(warped, (cw, ch), interpolation=cv2.INTER_AREA) if (warped.shape[1] != cw or warped.shape[0] != ch) else warped
    b = tmpl["border"]
    roi_blur = canon[int(b["top"] + 12):int(b["bottom"] - 12), int(b["left"] + 12):int(b["right"] - 12)]
    return float(cv2.Laplacian(roi_blur, cv2.CV_64F).var())


def measure_glare(warped: np.ndarray, tmpl: dict[str, Any]) -> tuple[float, float]:
    cw, ch = int(tmpl["canonicalWidth"]), int(tmpl["canonicalHeight"])
    canon = cv2.resize(warped, (cw, ch), interpolation=cv2.INTER_AREA) if (warped.shape[1] != cw or warped.shape[0] != ch) else warped
    b = tmpl["border"]
    x0 = max(0, min(cw - 20, int(round(b["left"] + 16))))
    x1 = max(x0 + 10, min(cw, int(round(b["right"] - 16))))
    y0 = max(0, min(ch - 20, int(round(b["top"] + 115))))
    y1 = max(y0 + 10, min(ch, int(round(b["bottom"] - 16))))
    samples = canon[y0:y1:3, x0:x1:3]
    if samples.size == 0:
        return 0.0, 0.0
    paper_median = int(np.median(samples))
    real_paper_frac = float(np.mean((samples >= 100) & (samples <= 244)))
    if paper_median >= 245 and real_paper_frac < 0.15:
        return 0.0, 0.0

    glare_thresh = max(252, min(254, paper_median + 16))
    tile = 20
    grid_cols = max(1, min(200, (x1 - x0) // tile))
    grid_rows = max(1, min(200, (y1 - y0) // tile))
    grid = np.zeros((grid_rows, grid_cols), dtype=np.uint8)
    for gy in range(grid_rows):
        ty = y0 + gy * tile
        for gx in range(grid_cols):
            tx = x0 + gx * tile
            patch = canon[ty:ty + tile:2, tx:tx + tile:2]
            if patch.size > 0 and np.mean(patch >= glare_thresh) >= 0.85 and not np.any(patch <= 140):
                grid[gy, gx] = 1

    total_tiles = grid_rows * grid_cols
    glare_tiles = int(np.count_nonzero(grid))
    num_labels, _, stats, _ = cv2.connectedComponentsWithStats(grid, connectivity=4)
    largest_blob = int(np.max(stats[1:, cv2.CC_STAT_AREA])) if num_labels > 1 else 0
    return glare_tiles / total_tiles, largest_blob / total_tiles


def scan_image(path: Path, tmpl: dict[str, Any]) -> dict[str, Any]:
    gray = cv2.imread(str(path), cv2.IMREAD_GRAYSCALE)
    if gray is None:
        return {"file": path.name, "accepted": False, "rejectReason": "unreadableImage"}

    ok, candidates, msg, meta = detect_page(gray, tmpl)
    if not ok:
        return {"file": path.name, "accepted": False, "rejectReason": "pageDetection", "message": msg, **meta}

    warped = None
    rotated180 = False
    max_off = 0.0
    fallback_warped = None
    for cand, is_outer in candidates:
        for map_outer in ([True, False] if is_outer else [False, True]):
            w, r180 = warp_and_orient(gray, cand, tmpl, map_outer_paper=map_outer)
            if fallback_warped is None:
                fallback_warped = w
            passed, off = verify_alignment(w, tmpl)
            max_off = off
            if passed:
                warped = w
                rotated180 = r180
                break
        if warped is not None:
            break

    if warped is None:
        if fallback_warped is not None:
            fb_blur = measure_blur_variance(fallback_warped, tmpl)
            if fb_blur < 16.0:
                return {"file": path.name, "accepted": False, "rejectReason": "blurry", "blurVariance": fb_blur}
            fb_glare, fb_blob = measure_glare(fallback_warped, tmpl)
            if fb_glare > 0.08 or fb_blob > 0.05:
                return {"file": path.name, "accepted": False, "rejectReason": "glare", "glareRatio": fb_glare, "largestGlareBlobRatio": fb_blob}
        return {"file": path.name, "accepted": False, "rejectReason": "alignmentFailed", "maxRuleOffset": max_off}

    blur_var = measure_blur_variance(warped, tmpl)
    if blur_var < 16.0:
        return {"file": path.name, "accepted": False, "rejectReason": "blurry", "blurVariance": blur_var}

    glare_ratio, largest_glare_blob = measure_glare(warped, tmpl)
    if glare_ratio > 0.08 or largest_glare_blob > 0.05:
        return {
            "file": path.name,
            "accepted": False,
            "rejectReason": "glare",
            "glareRatio": glare_ratio,
            "largestGlareBlobRatio": largest_glare_blob,
        }

    corrected = correct_illumination(warped, tmpl)
    refined = refine_block_centers(corrected, tmpl)

    s = tmpl["defaultScale"]
    r = tmpl["bubbleRadius"] * s
    h, w = corrected.shape[:2]
    row_ys = tmpl["rowYs"]

    # Precompute 0.8R disc offsets
    r_disc = 0.8 * r
    r_ceil = int(math.ceil(r_disc))
    offsets = [(dx, dy) for dy in range(-r_ceil, r_ceil + 1) for dx in range(-r_ceil, r_ceil + 1) if dx * dx + dy * dy <= r_disc * r_disc]

    cov_by_q: dict[int, list[float]] = {}
    all_covs: list[float] = []
    excl_sq = (r * 1.25) ** 2

    for block in tmpl["blocks"]:
        oxs = block["optionXs"]
        first_q = block["firstQuestion"]
        row_count = block["rowCount"]
        b_centers = [pt for ri in range(row_count) for pt in refined[first_q + ri]]

        x0 = max(0, int(math.floor((oxs[0] - tmpl["bubbleRadius"] - 4.0) * s)))
        x1 = min(w, int(math.ceil((oxs[-1] + tmpl["bubbleRadius"] + 4.0) * s)))
        y0 = max(0, int(math.floor((row_ys[0] - tmpl["bubbleRadius"] - 8.0) * s)))
        y1 = min(h, int(math.ceil((row_ys[-1] + tmpl["bubbleRadius"] + 8.0) * s)))

        paper_vals = []
        for y in range(y0, y1, 4):
            near = [c for c in b_centers if abs(c[1] - y) <= r * 1.25]
            for x in range(x0, x1, 4):
                if not any((x - c[0]) ** 2 + (y - c[1]) ** 2 <= excl_sq for c in near):
                    paper_vals.append(int(corrected[y, x]))
        paper_ref = float(np.median(paper_vals)) if paper_vals else 245.0
        cutoff = 0.65 * paper_ref

        for ri in range(row_count):
            q = first_q + ri
            q_covs = []
            for cx, cy in refined[q]:
                icx, icy = int(round(cx)), int(round(cy))
                dark = 0
                tot = 0
                for dx, dy in offsets:
                    px, py = icx + dx, icy + dy
                    if 0 <= px < w and 0 <= py < h:
                        tot += 1
                        if corrected[py, px] < cutoff:
                            dark += 1
                cov = dark / tot if tot else 0.0
                q_covs.append(cov)
                all_covs.append(cov)
            cov_by_q[q] = q_covs

    thr = compute_sheet_thresholds(all_covs)
    if not thr["isReadable"]:
        return {"file": path.name, "accepted": False, "rejectReason": "unreadableMarks", **thr}

    results = [decide(q, cov_by_q[q], thr["emptyT"], thr["filledT"]) for q in sorted(cov_by_q)]
    return {
        "file": path.name,
        "accepted": True,
        "rotated180": rotated180,
        "blurVariance": blur_var,
        "maxRuleOffset": max_off,
        "thresholds": thr,
        "questions": results,
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Python OMR Oracle (nri_160)")
    ap.add_argument("target", help="Image file or folder of sheet images")
    ap.add_argument("--json", dest="json_out", help="Write JSON results to file")
    args = ap.parse_args()

    tmpl = load_template()
    p = Path(args.target)
    files = sorted(p.glob("*.*")) if p.is_dir() else [p]
    imgs = [f for f in files if f.suffix.lower() in {".png", ".jpg", ".jpeg", ".bmp"}]

    outputs = [scan_image(f, tmpl) for f in imgs]
    if args.json_out:
        Path(args.json_out).write_text(json.dumps(outputs, indent=2), encoding="utf-8")
    else:
        for out in outputs:
            if out["accepted"]:
                marked = sum(1 for q in out["questions"] if q["status"] == "marked")
                flagged = sum(1 for q in out["questions"] if q["status"] in ("multiple", "ambiguous"))
                print(f"{out['file']}: ACCEPTED | marked={marked}, flagged={flagged}, quality={out['thresholds']['quality']:.2f}, lineErr={out['maxRuleOffset']:.2f}px")
            else:
                print(f"{out['file']}: REJECTED ({out['rejectReason']}) {out.get('message', '')}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
