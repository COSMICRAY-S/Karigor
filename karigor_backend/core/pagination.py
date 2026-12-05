"""Pagination helpers for DRF views and legacy-compatible endpoints."""

from rest_framework.pagination import PageNumberPagination
from rest_framework.response import Response


class StandardResultsSetPagination(PageNumberPagination):
    """Default page-number pagination across Karigor Khoj API."""

    page_size = 20
    page_size_query_param = 'page_size'
    max_page_size = 100


def paginate_or_list(view, queryset, serializer_class, context=None):
    """Paginate when ?page or ?page_size is passed; otherwise return list for legacy compatibility."""
    request = view.request
    if 'page' in request.query_params or 'page_size' in request.query_params:
        page = view.paginate_queryset(queryset)
        if page is not None:
            serializer = serializer_class(page, many=True, context=context or {'request': request})
            return view.get_paginated_response(serializer.data)
    serializer = serializer_class(queryset, many=True, context=context or {'request': request})
    return Response(serializer.data)
