"""Buat GIF ilustrasi eksperimen untuk README dari hasil yang sudah ada di outputs/ dan data/.

  uv run python scripts/buat_gif.py

Hasil di docs/gif/:
  crop_mata.gif        citra utuh -> kotak deteksi OWLv2 -> crop bermasker (skenario eye_mask)
  kurva_pelatihan.gif  akurasi validasi per epoch, fase 1 (backbone beku) lalu fase 2 (fine-tuning), seed 42
  gradcam.gif          Grad-CAM baseline vs eye_mask per arsitektur, seed 42
"""

from __future__ import annotations

import io
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs" / "gif"
ARCHS = {"vgg16": "VGG16", "resnet50": "ResNet50", "inceptionv3": "InceptionV3"}
KELAS = {"highly_fresh": "Sangat Segar", "fresh": "Segar", "not_fresh": "Tidak Segar"}


def _font(size: int) -> ImageFont.ImageFont:
    for f in ["/System/Library/Fonts/Supplemental/Arial.ttf", "/System/Library/Fonts/Helvetica.ttc"]:
        if Path(f).exists():
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


def _save(frames: list[Image.Image], name: str, ms: list[int] | int) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    pal = [f.convert("RGB").quantize(colors=128, method=Image.Quantize.MEDIANCUT) for f in frames]
    pal[0].save(OUT / name, save_all=True, append_images=pal[1:], duration=ms, loop=0, optimize=True)
    print(f"{OUT / name}: {len(frames)} frame, {(OUT / name).stat().st_size / 1e6:.2f} MB")


def crop_mata(n_per_kelas: int = 2, size: int = 300) -> None:
    df = pd.read_csv(ROOT / "data/splits_eye/mfed_split_seed42.csv")
    df = df[df["split"] == "test"]
    pick = pd.concat([g.sample(n_per_kelas, random_state=7) for _, g in df.groupby("label")])
    f_title, f_lab = _font(20), _font(16)
    frames, dur = [], []
    langkah = ["1. Citra utuh (skenario baseline)", "2. Deteksi mata zero-shot (OWLv2)",
               "3. Crop + masker lingkaran (skenario eye_mask)"]
    for _, r in pick.iterrows():
        im = Image.open(ROOT / r["path"]).convert("RGB")
        sx, sy = size / im.width, size / im.height
        full = im.resize((size, size))
        boxed = full.copy()
        ImageDraw.Draw(boxed).rectangle([r.box_x0 * sx, r.box_y0 * sy, r.box_x1 * sx, r.box_y1 * sy],
                                        outline=(255, 60, 60), width=4)
        eye = Image.open(ROOT / r["eye_path"]).convert("RGB").resize((size, size))
        panels = [full, boxed, eye]
        for k in range(3):
            canvas = Image.new("RGB", (3 * size + 40, size + 80), "white")
            d = ImageDraw.Draw(canvas)
            d.text((10, 8), langkah[k], fill="black", font=f_title)
            d.text((10, 36), f"Label: {KELAS[r['label']]}  ·  MFED data uji", fill=(90, 90, 90), font=f_lab)
            for j in range(k + 1):
                canvas.paste(panels[j], (10 + j * (size + 10), 70))
            frames.append(canvas)
            dur.append(900 if k < 2 else 1600)
    _save(frames, "crop_mata.gif", dur)


def kurva_pelatihan(run: str = "baseline", seed: int = 42) -> None:
    hist = {a: pd.read_csv(ROOT / f"outputs/{run}/seed{seed}/{a}/history.csv") for a in ARCHS}
    n_max = max(len(h) for h in hist.values())
    frames = []
    steps = list(range(2, n_max + 1, 2)) + [n_max] * 6
    for t in steps:
        fig, axes = plt.subplots(1, 3, figsize=(12, 3.8), dpi=80, sharey=True)
        for ax, (a, h) in zip(axes, hist.items()):
            b = h[h["phase"] == 2]["global_epoch"].min()
            ax.axvspan(0.5, b - 0.5, color="#e8eef7")
            ax.axvspan(b - 0.5, len(h) + 0.5, color="#fbeee6")
            s = h[h["global_epoch"] <= t]
            ax.plot(s["global_epoch"], s["accuracy"], color="#1f5fa8", lw=2, label="latih")
            ax.plot(s["global_epoch"], s["val_accuracy"], color="#d2691e", lw=2, label="validasi")
            ax.set_xlim(0.5, n_max + 0.5)
            ax.set_ylim(0.3, 1.0)
            ax.set_title(ARCHS[a], fontsize=12)
            ax.set_xlabel("epoch")
            ax.text(1.5, 0.33, "fase 1: beku", fontsize=9, color="#1f5fa8")
            ax.text(b + 0.5, 0.33, "fase 2: fine-tune", fontsize=9, color="#b0501a")
        axes[0].set_ylabel("akurasi")
        axes[0].legend(loc="upper left", fontsize=9)
        fig.suptitle(f"Kurva pelatihan skenario {run}, seed {seed} (early stopping pada val_loss)", fontsize=12)
        fig.tight_layout()
        buf = io.BytesIO()
        fig.savefig(buf, format="png")
        plt.close(fig)
        frames.append(Image.open(buf).copy())
    _save(frames, "kurva_pelatihan.gif", 120)


def gradcam(seed: int = 42, rows: tuple[int, ...] = (4, 1, 9), cell_h: int = 260) -> None:
    """Satu sampel per kelas (baris grid 12x2: Sangat Segar, Segar, Tidak Segar) disusun mendatar."""
    f = _font(20)
    frames = []
    for run, label in [("baseline", "Baseline: citra utuh"), ("eye_mask", "Eye mask: hanya area mata")]:
        for a, nama in ARCHS.items():
            g = Image.open(ROOT / f"outputs/{run}/seed{seed}/{a}/gradcam/gradcam_grid.png").convert("RGB")
            bands = _panel_rows(g)
            parts = [g.crop((0, max(0, bands[i][0] - 28), g.width, bands[i][1] + 4)) for i in rows]
            h = max(p.height for p in parts)
            w = int(g.width * cell_h / h)
            parts = [p.resize((w, cell_h)) for p in parts]
            canvas = Image.new("RGB", (w * len(parts) + 10 * (len(parts) - 1), cell_h + 40), "white")
            ImageDraw.Draw(canvas).text((10, 8), f"Grad-CAM {nama} · {label} · seed {seed}", fill="black", font=f)
            for k, p in enumerate(parts):
                canvas.paste(p, (k * (w + 10), 40))
            frames.append(canvas)
    _save(frames, "gradcam.gif", 2000)


def _panel_rows(g: Image.Image) -> list[tuple[int, int]]:
    """Rentang baris (y0, y1) tiap panel citra di grid Grad-CAM: deretan baris yang mayoritas bukan putih."""
    import numpy as np

    a = np.asarray(g.convert("L"))
    x0, x1 = int(g.width * 0.08), int(g.width * 0.42)  # kolom panel kiri
    filled = (a[:, x0:x1] < 245).mean(axis=1) > 0.3
    bands, start = [], None
    for y, v in enumerate(filled):
        if v and start is None:
            start = y
        elif not v and start is not None:
            if y - start > 40:
                bands.append((start, y))
            start = None
    if start is not None:
        bands.append((start, len(filled)))
    merged: list[tuple[int, int]] = []
    for b in bands:  # sorotan putih di dalam citra bisa memutus satu panel menjadi dua
        if merged and b[0] - merged[-1][1] < 30:
            merged[-1] = (merged[-1][0], b[1])
        else:
            merged.append(b)
    return merged


def _pad(im: Image.Image, h: int) -> Image.Image:
    c = Image.new("RGB", (im.width, h), "white")
    c.paste(im, (0, 0))
    return c


if __name__ == "__main__":
    crop_mata()
    kurva_pelatihan()
    gradcam()
