"""Django settings for Karigor Khoj backend."""

import os
from datetime import timedelta
from pathlib import Path
from urllib.parse import unquote, urlparse

from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parent.parent

load_dotenv(BASE_DIR / '.env')


def _get_bool(name: str, default: bool = False) -> bool:
    val = os.getenv(name)
    if val is None:
        return default
    return val.strip().lower() in ('1', 'true', 'yes', 'on')


def _build_database_config() -> dict:
    """Build DATABASES['default'] from environment variables.

    Uses PostgreSQL when DB_ENGINE=postgresql (or USE_POSTGRES=true), parsing
    DATABASE_URL safely even when the password contains special characters.
    Defaults to SQLite for local offline development/testing when unset.
    """
    db_engine = os.getenv('DB_ENGINE', '').strip().lower()
    use_postgres = _get_bool('USE_POSTGRES', False) or db_engine in ('postgres', 'postgresql')

    if use_postgres:
        database_url = os.getenv('DATABASE_URL', '').strip()
        if database_url:
            # Support passwords containing '@' by splitting scheme and authority from the right
            scheme_sep = database_url.find('://')
            if scheme_sep != -1:
                scheme = database_url[:scheme_sep]
                rest = database_url[scheme_sep + 3:]
                if '@' in rest:
                    userinfo, hostinfo = rest.rsplit('@', 1)
                    parsed = urlparse(f'{scheme}://{hostinfo}')
                    user_part, _, pass_part = userinfo.partition(':')
                    db_user = unquote(user_part)
                    db_password = unquote(pass_part)
                else:
                    parsed = urlparse(database_url)
                    db_user = unquote(parsed.username or '')
                    db_password = unquote(parsed.password or '')
                db_cfg = {
                    'ENGINE': 'django.db.backends.postgresql',
                    'NAME': parsed.path.lstrip('/') or os.getenv('DB_NAME', 'karigor_khoj'),
                    'USER': db_user or os.getenv('DB_USER', 'postgres'),
                    'PASSWORD': db_password or os.getenv('DB_PASSWORD', ''),
                    'HOST': parsed.hostname or os.getenv('DB_HOST', 'localhost'),
                    'PORT': str(parsed.port or os.getenv('DB_PORT', '5432')),
                    'CONN_MAX_AGE': int(os.getenv('DB_CONN_MAX_AGE', '60')),
                    'CONN_HEALTH_CHECKS': True,
                }
                sslmode = os.getenv('DB_SSLMODE', '').strip()
                if sslmode:
                    db_cfg['OPTIONS'] = {'sslmode': sslmode}
                return db_cfg

        db_cfg = {
            'ENGINE': 'django.db.backends.postgresql',
            'NAME': os.getenv('DB_NAME', 'karigor_khoj'),
            'USER': os.getenv('DB_USER', 'postgres'),
            'PASSWORD': os.getenv('DB_PASSWORD', ''),
            'HOST': os.getenv('DB_HOST', 'localhost'),
            'PORT': os.getenv('DB_PORT', '5432'),
            'CONN_MAX_AGE': int(os.getenv('DB_CONN_MAX_AGE', '60')),
            'CONN_HEALTH_CHECKS': True,
        }
        sslmode = os.getenv('DB_SSLMODE', '').strip()
        if sslmode:
            db_cfg['OPTIONS'] = {'sslmode': sslmode}
        return db_cfg

    return {
        'ENGINE': 'django.db.backends.sqlite3',
        'NAME': BASE_DIR / os.getenv('SQLITE_NAME', 'db.sqlite3'),
        'OPTIONS': {'timeout': 20},
    }


SECRET_KEY = os.getenv('DJANGO_SECRET_KEY') or os.getenv(
    'SECRET_KEY',
    'django-insecure-karigor-khoj-dev-only-change-in-production',
)

DEBUG = _get_bool('DJANGO_DEBUG', True)

_default_hosts = 'localhost,127.0.0.1,10.0.2.2,*' if DEBUG else 'localhost,127.0.0.1,10.0.2.2'
_allowed_hosts = os.getenv('DJANGO_ALLOWED_HOSTS', _default_hosts)
ALLOWED_HOSTS = [h.strip() for h in _allowed_hosts.split(',') if h.strip()]
if not DEBUG and '*' in ALLOWED_HOSTS:
    ALLOWED_HOSTS = [h for h in ALLOWED_HOSTS if h != '*'] or ['localhost', '127.0.0.1']

_csrf_origins = os.getenv('DJANGO_CSRF_TRUSTED_ORIGINS', '')
CSRF_TRUSTED_ORIGINS = [o.strip() for o in _csrf_origins.split(',') if o.strip()]

INSTALLED_APPS = [
    'django.contrib.admin',
    'django.contrib.auth',
    'django.contrib.contenttypes',
    'django.contrib.sessions',
    'django.contrib.messages',
    'django.contrib.staticfiles',
    # Third-party
    'channels',
    'rest_framework',
    'rest_framework_simplejwt',
    'rest_framework_simplejwt.token_blacklist',
    'corsheaders',
    'django_filters',
    'drf_spectacular',
    # Project apps
    'core',
    'accounts',
    'profiles',
    'bookings',
    'messaging',
    'ai_assistant',
    'notifications',
]

MIDDLEWARE = [
    'corsheaders.middleware.CorsMiddleware',
    'django.middleware.security.SecurityMiddleware',
    'django.contrib.sessions.middleware.SessionMiddleware',
    'django.middleware.common.CommonMiddleware',
    'django.middleware.csrf.CsrfViewMiddleware',
    'django.contrib.auth.middleware.AuthenticationMiddleware',
    'django.contrib.messages.middleware.MessageMiddleware',
    'django.middleware.clickjacking.XFrameOptionsMiddleware',
]

ROOT_URLCONF = 'config.urls'

TEMPLATES = [
    {
        'BACKEND': 'django.template.backends.django.DjangoTemplates',
        'DIRS': [],
        'APP_DIRS': True,
        'OPTIONS': {
            'context_processors': [
                'django.template.context_processors.debug',
                'django.template.context_processors.request',
                'django.contrib.auth.context_processors.auth',
                'django.contrib.messages.context_processors.messages',
            ],
        },
    },
]

WSGI_APPLICATION = 'config.wsgi.application'
ASGI_APPLICATION = 'config.asgi.application'

DATABASES = {
    'default': _build_database_config(),
}

AUTH_USER_MODEL = 'accounts.User'

AUTH_PASSWORD_VALIDATORS = [
    {'NAME': 'django.contrib.auth.password_validation.UserAttributeSimilarityValidator'},
    {'NAME': 'django.contrib.auth.password_validation.MinimumLengthValidator', 'OPTIONS': {'min_length': 6}},
    {'NAME': 'django.contrib.auth.password_validation.CommonPasswordValidator'},
    {'NAME': 'django.contrib.auth.password_validation.NumericPasswordValidator'},
]

LANGUAGE_CODE = 'en-us'
TIME_ZONE = 'Asia/Dhaka'
USE_I18N = True
USE_TZ = True

STATIC_URL = '/static/'
STATIC_ROOT = BASE_DIR / 'staticfiles'

MEDIA_URL = '/media/'
MEDIA_ROOT = BASE_DIR / 'media'

DEFAULT_AUTO_FIELD = 'django.db.models.BigAutoField'

# CORS
_cors_origins = os.getenv('CORS_ALLOWED_ORIGINS', '')
if _cors_origins:
    CORS_ALLOWED_ORIGINS = [o.strip() for o in _cors_origins.split(',') if o.strip()]
    CORS_ALLOW_ALL_ORIGINS = False
else:
    CORS_ALLOW_ALL_ORIGINS = DEBUG

# DRF
REST_FRAMEWORK = {
    'DEFAULT_AUTHENTICATION_CLASSES': (
        'rest_framework_simplejwt.authentication.JWTAuthentication',
    ),
    'DEFAULT_PERMISSION_CLASSES': (
        'rest_framework.permissions.IsAuthenticated',
    ),
    'DEFAULT_PAGINATION_CLASS': 'core.pagination.StandardResultsSetPagination',
    'PAGE_SIZE': 20,
    'DEFAULT_FILTER_BACKENDS': (
        'django_filters.rest_framework.DjangoFilterBackend',
        'rest_framework.filters.SearchFilter',
        'rest_framework.filters.OrderingFilter',
    ),
    'DEFAULT_SCHEMA_CLASS': 'drf_spectacular.openapi.AutoSchema',
    'EXCEPTION_HANDLER': 'core.exceptions.custom_exception_handler',
}

SIMPLE_JWT = {
    'ACCESS_TOKEN_LIFETIME': timedelta(days=int(os.getenv('JWT_ACCESS_DAYS', '7'))),
    'REFRESH_TOKEN_LIFETIME': timedelta(days=int(os.getenv('JWT_REFRESH_DAYS', '30'))),
    'ROTATE_REFRESH_TOKENS': True,
    'BLACKLIST_AFTER_ROTATION': True,
    'AUTH_HEADER_TYPES': ('Bearer',),
    'USER_ID_FIELD': 'id',
    'USER_ID_CLAIM': 'user_id',
}

SPECTACULAR_SETTINGS = {
    'TITLE': 'Karigor Khoj API',
    'DESCRIPTION': 'Backend API for Karigor Khoj local service marketplace',
    'VERSION': '2.0.0',
    'SERVE_INCLUDE_SCHEMA': False,
}

MAX_UPLOAD_IMAGE_SIZE_MB = int(os.getenv('MAX_UPLOAD_IMAGE_SIZE_MB', '5'))

# Email / verification settings. Account verification is controlled by the backend environment.
_smtp_user = os.getenv('EMAIL_HOST_USER', '').strip()
_smtp_pass = ''.join(os.getenv('EMAIL_HOST_PASSWORD', '').split())
if _smtp_user and _smtp_pass:
    EMAIL_BACKEND = os.getenv('EMAIL_BACKEND', 'django.core.mail.backends.smtp.EmailBackend')
else:
    EMAIL_BACKEND = os.getenv('EMAIL_BACKEND', 'django.core.mail.backends.console.EmailBackend')

EMAIL_HOST = os.getenv('EMAIL_HOST', 'smtp.gmail.com')
EMAIL_PORT = int(os.getenv('EMAIL_PORT', '587'))
EMAIL_USE_TLS = _get_bool('EMAIL_USE_TLS', True)
EMAIL_HOST_USER = _smtp_user
EMAIL_HOST_PASSWORD = _smtp_pass
EMAIL_TIMEOUT = int(os.getenv('EMAIL_TIMEOUT', '15'))
DEFAULT_FROM_EMAIL = os.getenv('DEFAULT_FROM_EMAIL', _smtp_user or 'noreply@karigorkhoj.local')

OTP_EXPIRY_MINUTES = int(os.getenv('OTP_EXPIRY_MINUTES', '10'))
OTP_RESEND_COOLDOWN_SECONDS = int(os.getenv('OTP_RESEND_COOLDOWN_SECONDS', '30'))
OTP_MAX_RESENDS_PER_WINDOW = int(os.getenv('OTP_MAX_RESENDS_PER_WINDOW', '5'))
DEVICE_TRUST_DAYS = int(os.getenv('DEVICE_TRUST_DAYS', '30'))
AUTH_REQUIRE_VERIFICATION = _get_bool('AUTH_REQUIRE_VERIFICATION', True)

# Channels / WebSockets (InMemory default for local dev; optional REDIS_URL in production)
_redis_url = os.getenv('REDIS_URL', '').strip()
if _redis_url:
    CHANNEL_LAYERS = {
        'default': {
            'BACKEND': 'channels_redis.core.RedisChannelLayer',
            'CONFIG': {'hosts': [_redis_url]},
        }
    }
else:
    CHANNEL_LAYERS = {
        'default': {
            'BACKEND': 'channels.layers.InMemoryChannelLayer',
        }
    }

# Google Gemini AI Configuration (server-side only)
GEMINI_API_KEY = os.getenv('GEMINI_API_KEY', '').strip()
GEMINI_MODEL = os.getenv('GEMINI_MODEL', 'gemini-3.5-flash-lite').strip()
GEMINI_TIMEOUT_MS = int(os.getenv('GEMINI_TIMEOUT_MS', '15000'))
AI_MAX_PROMPT_CHARS = int(os.getenv('AI_MAX_PROMPT_CHARS', '2000'))
AI_RATE_LIMIT_PER_MINUTE = int(os.getenv('AI_RATE_LIMIT_PER_MINUTE', '20'))

# Production Security Hardening (opt-in or active when DJANGO_DEBUG=False)
SECURE_CONTENT_TYPE_NOSNIFF = True
X_FRAME_OPTIONS = 'DENY'
if not DEBUG:
    SECURE_SSL_REDIRECT = _get_bool('DJANGO_SECURE_SSL_REDIRECT', True)
    SESSION_COOKIE_SECURE = _get_bool('DJANGO_SESSION_COOKIE_SECURE', True)
    CSRF_COOKIE_SECURE = _get_bool('DJANGO_CSRF_COOKIE_SECURE', True)
    SECURE_HSTS_SECONDS = int(os.getenv('DJANGO_SECURE_HSTS_SECONDS', '31536000'))
    SECURE_HSTS_INCLUDE_SUBDOMAINS = _get_bool('DJANGO_SECURE_HSTS_INCLUDE_SUBDOMAINS', True)
    SECURE_HSTS_PRELOAD = _get_bool('DJANGO_SECURE_HSTS_PRELOAD', False)
    if _get_bool('DJANGO_USE_X_FORWARDED_PROTO', True):
        SECURE_PROXY_SSL_HEADER = ('HTTP_X_FORWARDED_PROTO', 'https')

# Structured Logging (never logs secrets, passwords, or API keys)
LOG_DIR = Path(os.getenv('DJANGO_LOG_DIR', str(BASE_DIR / 'logs')))
LOG_DIR.mkdir(parents=True, exist_ok=True)
LOG_LEVEL = os.getenv('DJANGO_LOG_LEVEL', 'INFO' if not DEBUG else 'WARNING').upper()

LOGGING = {
    'version': 1,
    'disable_existing_loggers': False,
    'formatters': {
        'structured': {
            'format': '%(asctime)s [%(levelname)s] %(name)s: %(message)s',
        },
    },
    'handlers': {
        'console': {
            'class': 'logging.StreamHandler',
            'formatter': 'structured',
        },
        'file': {
            'class': 'logging.handlers.RotatingFileHandler',
            'filename': str(LOG_DIR / 'karigor.log'),
            'maxBytes': 5 * 1024 * 1024,
            'backupCount': 5,
            'encoding': 'utf-8',
            'formatter': 'structured',
        },
    },
    'root': {
        'handlers': ['console', 'file'],
        'level': LOG_LEVEL,
    },
    'loggers': {
        'django': {
            'handlers': ['console', 'file'],
            'level': LOG_LEVEL,
            'propagate': False,
        },
        'django.request': {
            'handlers': ['console', 'file'],
            'level': 'WARNING',
            'propagate': False,
        },
        'channels': {
            'handlers': ['console', 'file'],
            'level': LOG_LEVEL,
            'propagate': False,
        },
    },
}
