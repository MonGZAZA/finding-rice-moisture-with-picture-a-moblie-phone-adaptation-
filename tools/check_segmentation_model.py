"""CPU Lite-interpreter smoke check; this is not a segmentation accuracy benchmark.

Run with PyTorch 1.13.1, NumPy <2 and Pillow (Python 3.10 supports that wheel).
The JSON records the artifact and actual runtime that were tested.
"""
import hashlib
import io
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps
import torch
import torch.jit.mobile as mobile

ROOT = Path(__file__).resolve().parents[1]
MODEL = ROOT / 'assets/models/deeplabv3_singlechan.ptl'
EXPECTED_HASH = '70c75f0b846d45f1f91ec18c31b7c8e32e24282f92831fb430cb986c5729aeb4'


def main():
    data = MODEL.read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    assert digest == EXPECTED_HASH, 'Wrong model or unresolved Git LFS pointer'
    # Buffer APIs avoid a Windows filename-reader issue in PyTorch's mobile API.
    version = mobile._get_model_bytecode_version(io.BytesIO(data))
    assert version == 8
    model = mobile._load_for_lite_interpreter(io.BytesIO(data), map_location='cpu')
    cases = []
    paths = ['assets/images/sample1.jpg',
             'datasets/segmentation/images/video_frames/IMG_0002_frame_000000.jpg']
    for relative in paths:
        path = ROOT / relative
        with Image.open(path) as original:
            image = ImageOps.exif_transpose(original).convert('RGB').resize(
                (256, 256), Image.Resampling.BILINEAR)
        tensor = torch.from_numpy(np.asarray(image).copy()).permute(2, 0, 1).float() / 255
        tensor = (tensor - torch.tensor([.485, .456, .406])[:, None, None]) / torch.tensor([.229, .224, .225])[:, None, None]
        with torch.inference_mode():
            output = model(tensor.unsqueeze(0))
        assert tuple(output.shape) == (1, 1, 256, 256)
        assert bool(torch.isfinite(output).all())
        foreground = int((output >= 0).sum())
        assert 0 < foreground < 65536, f'Degenerate mask for {relative}'
        cases.append({'image': relative, 'image_sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
                      'output_shape': list(output.shape), 'foreground_pixels': foreground,
                      'logit_min': float(output.min()), 'logit_max': float(output.max())})
    report = {'runtime': torch.__version__, 'device': 'CPU', 'model_sha256': digest,
              'model_bytes': len(data), 'lite_bytecode_version': version,
              'preprocessing': 'EXIF upright RGB; PIL bilinear 256x256; CHW float32; ImageNet normalization',
              'scope': 'Artifact loading, tensor contract and non-degenerate outputs; not accuracy, training-normalization provenance or Android/iOS device validation.',
              'cases': cases}
    dest = ROOT / 'docs/verification/model_audit.json'
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
