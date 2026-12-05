"""Custom exception handling preserving DRF details and legacy 'error' field."""

from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import IntegrityError
from rest_framework import status
from rest_framework.response import Response
from rest_framework.views import exception_handler


def _flatten_error_message(data) -> str:
    if isinstance(data, dict):
        if 'error' in data:
            return str(data['error'])
        if 'detail' in data:
            return str(data['detail'])
        for key, value in data.items():
            msg = _flatten_error_message(value)
            if msg:
                return f'{key}: {msg}' if key not in ('non_field_errors',) else msg
    elif isinstance(data, list) and data:
        return _flatten_error_message(data[0])
    elif data is not None:
        return str(data)
    return 'Request failed'


def custom_exception_handler(exc, context):
    """Return consistent JSON errors with both DRF fields and a human-readable 'error' key."""
    if isinstance(exc, DjangoValidationError):
        detail = exc.message_dict if hasattr(exc, 'message_dict') else exc.messages
        return Response(
            {'error': _flatten_error_message(detail), 'detail': detail},
            status=status.HTTP_400_BAD_REQUEST,
        )

    response = exception_handler(exc, context)
    if response is not None:
        if isinstance(response.data, dict):
            if 'error' not in response.data:
                response.data['error'] = _flatten_error_message(response.data)
        elif isinstance(response.data, list):
            response.data = {
                'error': _flatten_error_message(response.data),
                'errors': response.data,
            }
        return response

    if isinstance(exc, IntegrityError):
        return Response(
            {'error': 'Database integrity constraint violated.'},
            status=status.HTTP_409_CONFLICT,
        )

    return None
