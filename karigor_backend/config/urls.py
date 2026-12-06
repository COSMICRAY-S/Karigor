"""Root URL configuration for Karigor Khoj API."""

from django.conf import settings
from django.conf.urls.static import static
from django.contrib import admin
from django.db import connections
from django.http import JsonResponse
from django.urls import include, path
from drf_spectacular.views import SpectacularAPIView, SpectacularSwaggerView


def health_check(request):
    return JsonResponse({'message': 'Karigor Khoj API চালু আছে ✅', 'status': 'ok', 'version': '2.0'})


def api_health_check(request):
    """Lightweight readiness probe verifying database connectivity without exposing secrets."""
    db_ok = True
    try:
        with connections['default'].cursor() as cursor:
            cursor.execute('SELECT 1')
            cursor.fetchone()
    except Exception:
        db_ok = False

    status_code = 200 if db_ok else 503
    return JsonResponse(
        {
            'status': 'ok' if db_ok else 'degraded',
            'database': 'ok' if db_ok else 'unavailable',
            'version': '2.0',
        },
        status=status_code,
    )


urlpatterns = [
    path('', health_check, name='health-check'),
    path('api/health/', api_health_check, name='api-health-check'),
    path('admin/', admin.site.urls),
    path('api/schema/', SpectacularAPIView.as_view(), name='schema'),
    path('api/docs/', SpectacularSwaggerView.as_view(url_name='schema'), name='swagger-ui'),
    path('api/', include('accounts.urls')),
    path('api/', include('profiles.urls')),
    path('api/', include('bookings.urls')),
    path('api/', include('messaging.urls')),
    path('api/', include('ai_assistant.urls')),
    path('api/', include('notifications.urls')),
]

if settings.DEBUG:
    urlpatterns += static(settings.MEDIA_URL, document_root=settings.MEDIA_ROOT)
