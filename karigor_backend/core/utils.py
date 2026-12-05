"""Shared utility functions and router helpers."""

import math
import os
from django.conf import settings
from django.core.exceptions import ValidationError
from PIL import Image
from rest_framework.routers import DefaultRouter


class OptionalSlashRouter(DefaultRouter):
    """DRF DefaultRouter matching URLs both with and without a trailing slash."""

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.trailing_slash = '/?'


def haversine_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    """Compute great-circle distance in kilometers between two WGS84 coordinates."""
    r = 6371.0
    phi1 = math.radians(lat1)
    phi2 = math.radians(lat2)
    d_phi = math.radians(lat2 - lat1)
    d_lambda = math.radians(lng2 - lng1)
    a = (
        math.sin(d_phi / 2.0) ** 2
        + math.cos(phi1) * math.cos(phi2) * (math.sin(d_lambda / 2.0) ** 2)
    )
    c = 2.0 * math.atan2(math.sqrt(a), math.sqrt(max(0.0, 1.0 - a)))
    return round(r * c, 2)


ALLOWED_IMAGE_EXTENSIONS = {'.jpg', '.jpeg', '.png', '.webp'}


def validate_image_file(file_obj) -> None:
    """Validate uploaded image extension, size, and integrity via Pillow."""
    max_bytes = getattr(settings, 'MAX_UPLOAD_IMAGE_SIZE_MB', 5) * 1024 * 1024
    if file_obj.size > max_bytes:
        raise ValidationError(
            f'Image size must not exceed {getattr(settings, "MAX_UPLOAD_IMAGE_SIZE_MB", 5)} MB.'
        )

    ext = os.path.splitext(file_obj.name or '')[1].lower()
    if ext not in ALLOWED_IMAGE_EXTENSIONS:
        raise ValidationError(
            f'Unsupported image extension "{ext}". Allowed: {", ".join(sorted(ALLOWED_IMAGE_EXTENSIONS))}.'
        )

    try:
        pos = file_obj.tell()
        with Image.open(file_obj) as img:
            img.verify()
        file_obj.seek(pos)
    except Exception as exc:
        raise ValidationError('Uploaded file is not a valid image.') from exc
