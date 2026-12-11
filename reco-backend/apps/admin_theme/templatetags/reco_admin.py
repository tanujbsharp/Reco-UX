"""Template tags for the Django Q pages in the admin: the tabs at the top and empty-page text."""
from django import template
from django.urls import NoReverseMatch, reverse
from django_q.conf import Conf
from django_q.models import OrmQ, Schedule, Task

register = template.Library()

# model name, tab label, what the page lists, what an empty page means
PAGES = (
    ('ormq', 'Queued',
     'Tasks waiting for the background worker to pick them up.',
     'Nothing is waiting. New tasks show up here until the worker starts them.'),
    ('success', 'Successful',
     'Tasks that finished without an error.',
     'No finished tasks yet.'),
    ('failure', 'Failed',
     'Tasks that stopped with an error. To run some again, select them and choose '
     '"Resubmit selected tasks to queue" from the actions menu.',
     'No failed tasks.'),
    ('schedule', 'Scheduled',
     'Tasks that run on a timer, such as nightly jobs.',
     'No scheduled tasks yet. Use "Add scheduled task" to create one.'),
)


def _page(model_name):
    return next((p for p in PAGES if p[0] == model_name), None)


def _count(model_name):
    if model_name == 'ormq':
        return OrmQ.objects.using(Conf.ORM or 'default').count()
    if model_name == 'success':
        return Task.objects.filter(success=True).count()
    if model_name == 'failure':
        return Task.objects.filter(success=False).count()
    return Schedule.objects.count()


@register.inclusion_tag('admin_theme/django_q_nav.html')
def django_q_nav(current):
    tabs = []
    for model_name, label, _intro, _empty in PAGES:
        try:
            url = reverse('admin:django_q_%s_changelist' % model_name)
        except NoReverseMatch:  # the queue page only exists with the database broker
            continue
        tabs.append({
            'name': model_name,
            'label': label,
            'url': url,
            'count': _count(model_name),
            'active': model_name == current,
        })
    page = _page(current)
    return {'tabs': tabs, 'intro': page[2] if page else ''}


@register.simple_tag
def django_q_empty_text(current):
    page = _page(current)
    return page[3] if page else 'Nothing here yet.'
