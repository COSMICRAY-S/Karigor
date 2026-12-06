"""JWT authentication middleware for Django Channels WebSocket connections."""

from urllib.parse import parse_qs

from channels.db import database_sync_to_async
from channels.middleware import BaseMiddleware
from django.contrib.auth.models import AnonymousUser
from rest_framework_simplejwt.tokens import AccessToken

from accounts.models import User


@database_sync_to_async
def _get_user_from_token(token_str: str):
    if not token_str:
        return AnonymousUser()
    try:
        token = AccessToken(token_str)
        user_id = token.get('user_id')
        if not user_id:
            return AnonymousUser()
        user = User.objects.filter(pk=user_id, is_active=True).first()
        return user or AnonymousUser()
    except Exception:
        return AnonymousUser()


class JWTAuthMiddleware(BaseMiddleware):
    """Populate scope['user'] from ?token= query parameter or Authorization Bearer header."""

    async def __call__(self, scope, receive, send):
        token_str = ''
        query_string = scope.get('query_string', b'').decode('utf-8')
        params = parse_qs(query_string)
        if 'token' in params and params['token']:
            token_str = params['token'][0]
        else:
            for header_name, header_val in scope.get('headers', []):
                if header_name == b'authorization':
                    val = header_val.decode('utf-8')
                    if val.lower().startswith('bearer '):
                        token_str = val[7:].strip()
                        break

        scope['user'] = await _get_user_from_token(token_str)
        return await super().__call__(scope, receive, send)
