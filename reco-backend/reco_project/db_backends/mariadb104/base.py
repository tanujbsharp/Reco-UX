"""
Dev-only MySQL backend for XAMPP's MariaDB 10.4 under Django 5.x.

Django 5 requires MariaDB 10.5+ and assumes INSERT ... RETURNING, which
10.4 lacks. This lowers the version floor and turns RETURNING off.
Production uses the stock backend.
"""
from django.db.backends.mysql import base, features


class DatabaseFeatures(features.DatabaseFeatures):
    minimum_database_version = (10, 4)
    can_return_columns_from_insert = False
    can_return_rows_from_bulk_insert = False


class DatabaseWrapper(base.DatabaseWrapper):
    features_class = DatabaseFeatures
