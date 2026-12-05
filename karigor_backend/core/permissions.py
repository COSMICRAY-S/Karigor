"""Reusable permission classes for role-based and object-level access control."""

from rest_framework import permissions


class IsSeeker(permissions.BasePermission):
    """Allow access only to authenticated users acting as seeker or holding a seeker profile."""

    message = 'Only service seekers can perform this action.'

    def has_permission(self, request, view):
        user = request.user
        if not user or not user.is_authenticated:
            return False
        return user.role == 'seeker' or hasattr(user, 'seeker_profile')


class IsKarigor(permissions.BasePermission):
    """Allow access only to authenticated users acting as karigor or holding a karigor profile."""

    message = 'Only service providers (Karigor) can perform this action.'

    def has_permission(self, request, view):
        user = request.user
        if not user or not user.is_authenticated:
            return False
        return user.role == 'karigor' or hasattr(user, 'karigor_profile')


class IsOwner(permissions.BasePermission):
    """Object-level permission ensuring obj.user == request.user."""

    message = 'You do not have permission to access or modify this resource.'

    def has_object_permission(self, request, view, obj):
        if request.user.is_staff:
            return True
        owner = getattr(obj, 'user', obj)
        return owner == request.user
