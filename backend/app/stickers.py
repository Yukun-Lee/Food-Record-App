"""Extract a whole meal with local U²-Net-p and add a white sticker edge.

Model/preprocessing references and licenses: backend/models/README.md.
Segmentation is decorative; it is never used to infer nutrient values.
"""
from functools import lru_cache
from pathlib import Path
import logging
import numpy as np
from PIL import Image, ImageFilter

logger = logging.getLogger(__name__)
MODEL_PATH = Path(__file__).resolve().parents[1] / 'models' / 'u2netp.onnx'


@lru_cache(maxsize=1)
def model_session():
    import onnxruntime as ort
    options = ort.SessionOptions()
    options.intra_op_num_threads = 2
    options.inter_op_num_threads = 1
    return ort.InferenceSession(str(MODEL_PATH), sess_options=options, providers=['CPUExecutionProvider'])


def foreground_mask(image):
    pixels = np.asarray(image.convert('RGB').resize((320, 320), Image.Resampling.LANCZOS), dtype=np.float32)
    pixels /= max(float(pixels.max()), 1.0)
    normalized = (pixels - np.array([.485,.456,.406], dtype=np.float32)) / np.array([.229,.224,.225], dtype=np.float32)
    tensor = normalized.transpose(2,0,1)[None].astype(np.float32)
    session = model_session()
    prediction = session.run(None, {session.get_inputs()[0].name: tensor})[0][0,0]
    low, high = float(prediction.min()), float(prediction.max())
    if not np.isfinite(prediction).all() or high-low < 1e-6:
        return None
    alpha = ((prediction-low)/(high-low)*255).astype(np.uint8)
    return Image.fromarray(alpha).resize(image.size, Image.Resampling.LANCZOS)


def food_sticker(image):
    try:
        source = image.convert('RGB')
        source.thumbnail((640,640))
        mask = foreground_mask(source)
        if mask is None:
            return None
        # Remove faint background and fill small holes while keeping the whole foreground.
        mask = mask.point(lambda v: 255 if v >= 128 else 0)
        coverage = np.count_nonzero(np.asarray(mask)) / (source.width * source.height)
        if not .05 <= coverage <= .97:
            return None
        mask = mask.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5))
        source = source.convert('RGBA')
        source.putalpha(mask.filter(ImageFilter.GaussianBlur(.6)))
        box = source.getbbox()
        if box is None:
            return None
        return white_outline(source.crop(box))
    except Exception:
        # A segmentation problem must not discard successful nutrition recognition.
        logger.warning('Meal sticker generation failed; original photo remains available', exc_info=True)
        return None


def white_outline(foreground):
    canvas = Image.new('RGBA', (foreground.width+24, foreground.height+24))
    canvas.alpha_composite(foreground, (12,12))
    result = Image.new('RGBA', canvas.size, 'white')
    result.putalpha(canvas.getchannel('A').filter(ImageFilter.MaxFilter(17)))
    result.alpha_composite(canvas)
    return result
