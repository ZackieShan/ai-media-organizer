"""Cleans the grain out of a rendered picture with Open Image Denoise.

    python3 denoise.py <in.png> <out.png>

Needs: pip install oidn numpy pillow. Only for look studies; the packaged
Blender on Linux is built without its own denoiser.
"""
import sys

import numpy as np
import oidn
from PIL import Image

source = np.asarray(Image.open(sys.argv[1]).convert("RGB"), dtype=np.float32) / 255.0
linear = np.where(source <= 0.04045, source / 12.92, ((source + 0.055) / 1.055) ** 2.4).astype(np.float32)
linear = np.ascontiguousarray(linear)
result = np.zeros_like(linear)
device = oidn.NewDevice()
oidn.CommitDevice(device)
clean = oidn.NewFilter(device, "RT")
oidn.SetSharedFilterImage(clean, "color", linear, oidn.FORMAT_FLOAT3, linear.shape[1], linear.shape[0])
oidn.SetSharedFilterImage(clean, "output", result, oidn.FORMAT_FLOAT3, linear.shape[1], linear.shape[0])
oidn.CommitFilter(clean)
oidn.ExecuteFilter(clean)
result = np.clip(result, 0.0, 1.0)
encoded = np.where(result <= 0.0031308, result * 12.92, 1.055 * result ** (1.0 / 2.4) - 0.055)
Image.fromarray((np.clip(encoded, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)).save(sys.argv[2])
oidn.ReleaseFilter(clean)
oidn.ReleaseDevice(device)
