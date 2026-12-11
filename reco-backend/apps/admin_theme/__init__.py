"""
Reco's look for the Django admin (white and blue, like a lighter Reco app), plus
friendlier pages for django-q's task queue.

It must come before django.contrib.admin in INSTALLED_APPS, so that its templates
override the admin's.
"""
