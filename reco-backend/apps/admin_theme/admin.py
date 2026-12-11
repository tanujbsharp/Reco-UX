"""
Friendlier admin pages for django-q, the background task queue.

Same data and the same actions as django-q's own pages, with columns that read
faster: what ran, when ("5 minutes ago", exact time on hover), how long it took,
and how it ended.
"""
from django.contrib import admin
from django.urls import reverse
from django.utils import timezone
from django.utils.html import format_html
from django.utils.timesince import timesince

from django_q import admin as django_q_admin  # registers django-q's pages, which are replaced below
from django_q.models import Failure, OrmQ, Schedule, Success

admin.site.site_header = 'Bsharp Reco'
admin.site.site_title = 'Bsharp Reco admin'
admin.site.index_title = 'Admin'
admin.site.site_url = None  # the backend has no home page, so hide "View site"


# ---- Display helpers -------------------------------------------------------------

def when(value):
    """'5 minutes ago' or 'in 3 hours', with the exact time on hover."""
    if not value:
        return '-'
    now = timezone.now()
    seconds = (now - value).total_seconds()
    if abs(seconds) < 60:
        text = 'just now' if seconds >= 0 else 'in under a minute'
    elif seconds > 0:
        text = timesince(value, now, depth=1) + ' ago'
    else:
        text = 'in ' + timesince(now, value, depth=1)
    exact = timezone.localtime(value).strftime('%d %b %Y, %H:%M:%S')
    return format_html('<span class="dq-time" title="{}">{}</span>', exact, text)


def duration(seconds):
    if seconds is None:
        return '-'
    if seconds < 1:
        return '%d ms' % round(seconds * 1000)
    if seconds < 60:
        return '%.1f s' % seconds
    minutes, secs = divmod(round(seconds), 60)
    if minutes < 60:
        return '%d min %d s' % (minutes, secs)
    hours, minutes = divmod(minutes, 60)
    return '%d h %d min' % (hours, minutes)


def function(path, second_line=None):
    """
    A task cell: the function's own name on top (crawl_product) and, under it, the given
    second line or else the module (apps.crawl.crawler). The full path shows on hover.
    """
    if not path:
        return '-'
    module, _, name = str(path).rpartition('.')
    return format_html(
        '<span class="dq-func" title="{}"><span class="dq-func__name">{}</span>'
        '<span class="dq-func__sub">{}</span></span>',
        path, name, second_line if second_line is not None else module,
    )


def badge(text, kind='ok'):
    return format_html('<span class="dq-badge dq-badge--{}">{}</span>', kind, text)


def first_line(value, limit):
    text = str(value if value is not None else '').strip()
    line = text.splitlines()[0] if text else ''
    return line if len(line) <= limit else line[:limit - 3] + '...'


def muted(text):
    return format_html('<span class="dq-muted">{}</span>', text)


# ---- Successful and failed tasks --------------------------------------------------

TASK_FIELDSETS = (
    (None, {'fields': ('func', 'name', 'group', 'started', 'stopped', 'attempt_count')}),
    ('Input', {'fields': ('args', 'kwargs', 'hook')}),
    ('Result', {'fields': ('result',)}),
    ('Details', {'fields': ('id', 'cluster', 'success'), 'classes': ('collapse',)}),
)


class TaskColumns:
    """Columns shared by the successful and failed task pages."""

    @admin.display(description='Task', ordering='func')
    def function_col(self, obj):
        return function(obj.func, obj.name)

    @admin.display(description='Started', ordering='started')
    def started_col(self, obj):
        return when(obj.started)

    @admin.display(description='Took')
    def took_col(self, obj):
        return duration(obj.time_taken())

    @admin.display(description='Tries', ordering='attempt_count')
    def tries_col(self, obj):
        return obj.attempt_count


admin.site.unregister(Success)
admin.site.unregister(Failure)


@admin.register(Success)
class SuccessAdmin(TaskColumns, django_q_admin.TaskAdmin):
    list_display = ('function_col', 'group', 'started_col', 'took_col', 'result_col')
    list_display_links = ('function_col',)
    list_filter = ('group',)
    ordering = ('-started',)
    list_per_page = 50
    fieldsets = TASK_FIELDSETS

    @admin.display(description='Result')
    def result_col(self, obj):
        return format_html('<span class="dq-result">{}</span>', first_line(obj.result, 80))


@admin.register(Failure)
class FailureAdmin(TaskColumns, django_q_admin.FailAdmin):
    list_display = ('function_col', 'group', 'failed_col', 'tries_col', 'error_col')
    list_display_links = ('function_col',)
    list_filter = ('group',)
    ordering = ('-stopped',)
    list_per_page = 50
    fieldsets = TASK_FIELDSETS

    @admin.display(description='Failed', ordering='stopped')
    def failed_col(self, obj):
        return when(obj.stopped)

    @admin.display(description='Error')
    def error_col(self, obj):
        # django-q stores "<error> : <traceback>"; the list shows just the error.
        message = str(obj.result or '').split(' : Traceback')[0]
        return format_html('<span class="dq-error">{}</span>', first_line(message, 110))


# ---- Scheduled tasks -----------------------------------------------------------------

HOW_OFTEN = {
    Schedule.ONCE: 'Once',
    Schedule.HOURLY: 'Every hour',
    Schedule.DAILY: 'Every day',
    Schedule.WEEKLY: 'Every week',
    Schedule.BIWEEKLY: 'Every 2 weeks',
    Schedule.MONTHLY: 'Every month',
    Schedule.BIMONTHLY: 'Every 2 months',
    Schedule.QUARTERLY: 'Every 3 months',
    Schedule.YEARLY: 'Every year',
}

admin.site.unregister(Schedule)


@admin.register(Schedule)
class ScheduleAdmin(django_q_admin.ScheduleAdmin):
    list_display = ('name_col', 'how_often', 'next_run_col', 'last_run_col', 'repeats_col')
    list_display_links = ('name_col',)
    list_filter = ('schedule_type',)
    ordering = ('next_run',)
    fieldsets = (
        (None, {'fields': ('name', 'func', 'args', 'kwargs')}),
        ('When', {'fields': ('schedule_type', 'minutes', 'cron', 'next_run', 'repeats')}),
        ('Advanced', {'fields': ('hook', 'cluster', 'intended_date_kwarg', 'task'), 'classes': ('collapse',)}),
    )

    def get_readonly_fields(self, request, obj=None):
        # 'task' (the last run's id) is set by django-q and can't be edited.
        return tuple(super().get_readonly_fields(request, obj)) + ('task',)

    @admin.display(description='Schedule', ordering='name')
    def name_col(self, obj):
        # The schedule's name on top, the function it runs underneath.
        return format_html(
            '<span class="dq-func" title="{}"><span class="dq-func__label">{}</span>'
            '<span class="dq-func__sub dq-mono">{}</span></span>',
            obj.func, obj.name or '(no name)', str(obj.func).rpartition('.')[2],
        )

    @admin.display(description='How often', ordering='schedule_type')
    def how_often(self, obj):
        if obj.schedule_type == Schedule.MINUTES:
            return 'Every %s min' % (obj.minutes or 1)
        if obj.schedule_type == Schedule.CRON:
            return format_html('Cron <code>{}</code>', obj.cron or '')
        return HOW_OFTEN.get(obj.schedule_type, obj.get_schedule_type_display())

    @admin.display(description='Next run', ordering='next_run')
    def next_run_col(self, obj):
        return when(obj.next_run)

    @admin.display(description='Last run')
    def last_run_col(self, obj):
        # task_id, task_name and task_success come from django-q's get_queryset.
        if obj.task_name is None:
            return muted('Not run yet')
        if obj.task_success:
            url = reverse('admin:django_q_success_change', args=(obj.task_id,))
            return format_html('<a href="{}">{}</a>', url, badge('Succeeded'))
        url = reverse('admin:django_q_failure_change', args=(obj.task_id,))
        return format_html('<a href="{}">{}</a>', url, badge('Failed', 'failed'))

    @admin.display(description='Repeats', ordering='repeats')
    def repeats_col(self, obj):
        if obj.repeats is None or obj.repeats < 0:
            return 'Forever'
        if obj.repeats == 0:
            return muted('Done')
        return '%d more' % obj.repeats


# ---- Queued tasks (only with the database broker) ---------------------------------

if admin.site.is_registered(OrmQ):
    admin.site.unregister(OrmQ)

    @admin.register(OrmQ)
    class QueueAdmin(django_q_admin.QueueAdmin):
        list_display = ('function_col', 'group_col', 'state_col', 'lock_col')
        list_display_links = ('function_col',)
        ordering = ('lock',)

        @admin.display(description='Task')
        def function_col(self, obj):
            return function(obj.func(), obj.name())

        @admin.display(description='Group')
        def group_col(self, obj):
            return obj.group() or '-'

        @staticmethod
        def is_running(obj):
            # The broker sets the lock to the enqueue time, and a worker pushes it into
            # the future while it works on the task.
            return bool(obj.lock and obj.lock > timezone.now())

        @admin.display(description='State', ordering='lock')
        def state_col(self, obj):
            return badge('Running') if self.is_running(obj) else badge('Waiting', 'waiting')

        @admin.display(description='Queued', ordering='lock')
        def lock_col(self, obj):
            return '-' if self.is_running(obj) else when(obj.lock)
