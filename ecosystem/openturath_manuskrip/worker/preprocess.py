"""Field image pre-processing: streaming 1-page PDF render, auto-orient, Arabic spread split (right->left), hasyiyah detection."""
from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
from typing import Iterator

from PIL import Image, ImageOps

MAX_LONG_EDGE_PX = 2000
DOUBLE_PAGE_RATIO_THRESHOLD = 1.25


@dataclass
class PreparedPage:
    page_no: int
    spread_side: str  # 'single' | 'right' | 'left'
    image_path: Path
    width: int
    height: int
    ink_ratio: float
    has_hasyiyah: bool


def compute_ink_ratio(img: Image.Image, threshold: int = 185) -> float:
    """Estimate fraction of dark ink pixels (0.0 .. 1.0) quickly on a downscaled grayscale copy."""
    gray = img.convert("L")
    gray.thumbnail((400, 400))
    pixels = gray.tobytes()
    if not pixels:
        return 0.0
    dark = sum(1 for p in pixels if p < threshold)
    return round(dark / len(pixels), 4)


def downscale_image(img: Image.Image, max_edge: int = MAX_LONG_EDGE_PX) -> Image.Image:
    w, h = img.size
    longest = max(w, h)
    if longest <= max_edge:
        return img
    scale = max_edge / float(longest)
    return img.resize((max(1, round(w * scale)), max(1, round(h * scale))), Image.Resampling.LANCZOS)


def auto_orient_image(img: Image.Image) -> Image.Image:
    """Apply EXIF orientation cleanly."""
    return ImageOps.exif_transpose(img)


def _find_center_gutter_x(img: Image.Image) -> tuple[int, bool]:
    """Detect vertical fold/gutter near center (40%..60% width) of a wide spread."""
    gray = img.convert("L")
    w, h = gray.size
    # Sample downscaled vertical column mean intensities
    sw = min(w, 400)
    sh = min(h, 400)
    small = gray.resize((sw, sh), Image.Resampling.BILINEAR)
    px = small.load()

    x_start = int(sw * 0.40)
    x_end = int(sw * 0.60)
    col_means: list[tuple[int, float]] = []
    for x in range(x_start, x_end):
        s = 0
        for y in range(int(sh * 0.10), int(sh * 0.90)):
            s += px[x, y]
        col_means.append((x, s / max(1, int(sh * 0.80))))

    if not col_means:
        return w // 2, False

    # Either a dark spine shadow (local minimum) or a wide bright blank gutter (local maximum)
    avg_all = sum(m for _, m in col_means) / len(col_means)
    min_x, min_val = min(col_means, key=lambda t: t[1])
    max_x, max_val = max(col_means, key=lambda t: t[1])

    if avg_all - min_val >= 14.0:
        return round((min_x / sw) * w), True
    if max_val - avg_all >= 10.0 or max_val >= 235.0:
        return round((max_x / sw) * w), True
    return w // 2, (w / max(1, h)) >= 1.32


def split_double_page_spread(img: Image.Image) -> list[tuple[Image.Image, str]]:
    """If w/h > 1.25 and center gutter detected, split RIGHT page first then LEFT page (Arabic reading order)."""
    w, h = img.size
    ratio = w / max(1, h)
    if ratio <= DOUBLE_PAGE_RATIO_THRESHOLD:
        return [(img, "single")]

    split_x, detected = _find_center_gutter_x(img)
    if not detected:
        return [(img, "single")]

    # Guard against lopsided splits
    split_x = max(int(w * 0.42), min(int(w * 0.58), split_x))
    right_page = img.crop((split_x, 0, w, h))
    left_page = img.crop((0, 0, split_x, h))
    # Arabic reading order: RIGHT page first, then LEFT page!
    return [(right_page, "right"), (left_page, "left")]


def detect_complex_hasyiyah(img: Image.Image, threshold: int = 185) -> bool:
    """Detect significant ink present in outer margin bands on >= 3 sides (typical matn + marginalia frame)."""
    gray = img.convert("L")
    gray.thumbnail((300, 420))
    w, h = gray.size
    if w < 60 or h < 60:
        return False
    px = gray.load()

    def band_ink(x0: int, y0: int, x1: int, y1: int) -> float:
        total = max(1, (x1 - x0) * (y1 - y0))
        dark = 0
        for y in range(y0, y1):
            for x in range(x0, x1):
                if px[x, y] < threshold:
                    dark += 1
        return dark / total

    mx = int(w * 0.14)
    my = int(h * 0.12)
    sides = [
        band_ink(0, my, mx, h - my),           # left margin
        band_ink(w - mx, my, w, h - my),       # right margin
        band_ink(mx, 0, w - mx, my),           # top margin
        band_ink(mx, h - my, w - mx, h),       # bottom margin
    ]
    center_ink = band_ink(mx, my, w - mx, h - my)
    # Complex hasyiyah: dense central matn + active writing in at least 3 margin bands
    active_margins = sum(1 for s in sides if s >= 0.035)
    return center_ink >= 0.04 and active_margins >= 3


def prepare_image_file(
    src_path: Path,
    work_dir: Path,
    page_no: int,
) -> list[PreparedPage]:
    work_dir.mkdir(parents=True, exist_ok=True)
    with Image.open(src_path) as raw:
        oriented = auto_orient_image(raw.convert("RGB"))
        parts = split_double_page_spread(oriented)
        results: list[PreparedPage] = []
        for sub_img, side in parts:
            scaled = downscale_image(sub_img, MAX_LONG_EDGE_PX)
            ink = compute_ink_ratio(scaled)
            hasyiyah = detect_complex_hasyiyah(scaled)
            out_path = work_dir / f"prep_p{page_no:04d}_{side}.jpg"
            scaled.save(out_path, format="JPEG", quality=88, optimize=True)
            results.append(
                PreparedPage(
                    page_no=page_no,
                    spread_side=side,
                    image_path=out_path,
                    width=scaled.width,
                    height=scaled.height,
                    ink_ratio=ink,
                    has_hasyiyah=hasyiyah,
                )
            )
        return results


def count_pdf_pages(pdf_path: Path) -> int:
    import pymupdf

    with pymupdf.open(str(pdf_path)) as doc:
        return len(doc)


def iter_pdf_pages_streaming(
    pdf_path: Path,
    work_dir: Path,
    page_numbers: list[int] | None = None,
    cleanup_after_yield: bool = True,
) -> Iterator[PreparedPage]:
    """Stream-render 1 PDF page per iteration (max 2000px) and delete temp files after yield to stay OOM-free."""
    import pymupdf

    work_dir.mkdir(parents=True, exist_ok=True)
    with pymupdf.open(str(pdf_path)) as doc:
        total = len(doc)
        targets = page_numbers if page_numbers is not None else list(range(1, total + 1))
        for pno in targets:
            if pno < 1 or pno > total:
                continue
            page = doc[pno - 1]
            rect = page.rect
            longest = max(rect.width, rect.height, 1.0)
            zoom = min(2.5, MAX_LONG_EDGE_PX / longest)
            pix = page.get_pixmap(matrix=pymupdf.Matrix(zoom, zoom), alpha=False)
            raw_img = Image.frombytes("RGB", [pix.width, pix.height], pix.samples)
            del pix

            parts = split_double_page_spread(raw_img)
            del raw_img

            for sub_img, side in parts:
                scaled = downscale_image(sub_img, MAX_LONG_EDGE_PX)
                ink = compute_ink_ratio(scaled)
                hasyiyah = detect_complex_hasyiyah(scaled)
                out_path = work_dir / f"stream_p{pno:04d}_{side}.jpg"
                scaled.save(out_path, format="JPEG", quality=88, optimize=True)
                prepared = PreparedPage(
                    page_no=pno,
                    spread_side=side,
                    image_path=out_path,
                    width=scaled.width,
                    height=scaled.height,
                    ink_ratio=ink,
                    has_hasyiyah=hasyiyah,
                )
                try:
                    yield prepared
                finally:
                    if cleanup_after_yield:
                        out_path.unlink(missing_ok=True)
