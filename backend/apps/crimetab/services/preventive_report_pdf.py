"""
A Preventive case's PDF: the look of the case report (force title, subtitle, label / value
table) with only the sections and fields of module_settings preventive / pdf_report.
Nothing about which field is printed, or its label, is typed here.
"""
import re

from apps.cases import preventive_reminders as R
from apps.crimetab.services.case_report_pdf import _text, render_report_pdf

_ISO = re.compile(r'^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2}))?')
# pictures the PDF font cannot draw (e.g. the icon of a risk flag)
_PICTURES = re.compile('[𐀀-􏿿☀-➿️]')


def _shown(value):
    """A value as printed; stored ISO dates become dd/mm/yyyy (and time)."""
    text = _PICTURES.sub('', _text(value)).strip()
    match = _ISO.match(text)
    if not match:
        return text
    year, month, day, hour, minute = match.groups()
    date = f'{day}/{month}/{year}'
    return f'{date} {hour}:{minute}' if hour and (hour, minute) != ('00', '00') else date


def _values(extra, keys):
    """The first filled answer among `keys` (nested objects too); a list of words is joined."""
    text = R._first_text(extra, keys)
    if text:
        return _shown(text)
    for lst in R._lists_under(extra, set(keys)):
        joined = _text(lst)
        if joined:
            return joined
    return ''


def _plain_rows(case, extra, specs, status_label):
    rows = []
    for spec in specs or []:
        if spec.get('status'):
            value = status_label
        else:
            value = _values(extra, spec.get('keys') or [])
            if not value and spec.get('record'):
                value = _shown(getattr(case, spec['record'], None))
        if value:
            rows.append(('row', spec.get('label') or '', value))
    return rows


def _entries(extra, data, section):
    """The list entries of a section, one per identity (the same entry is saved under several keys)."""
    sources = []
    role = section.get('persons_role')
    if role:
        sources += [p for p in data.get('persons') or []
                    if isinstance(p, dict) and str(p.get('role') or '').lower() == role]
    for lst in R._lists_under(extra, set(section.get('lists') or [])):
        sources += [i for i in lst if isinstance(i, dict)]

    merged = {}
    for item in sources:
        identity = tuple(_text(item.get(k)).lower() for k in section.get('identity') or [])
        values = {}
        for field in section.get('fields') or []:
            value = next((_shown(item.get(k)) for k in field.get('keys') or [] if _shown(item.get(k))), '')
            if value:
                values[field.get('label') or ''] = value
        if not values:
            continue
        # entries with the same name (or action) are one entry: fill its gaps
        key = next((part for part in identity if part), None) or tuple(sorted(values.items()))
        target = merged.setdefault(key, {})
        for label, value in values.items():
            target.setdefault(label, value)
    order = [f.get('label') or '' for f in section.get('fields') or []]
    return [[(label, entry[label]) for label in order if label in entry] for entry in merged.values()]


def preventive_report_rows(case, data, config):
    """[(kind, label, value)] like case_report_rows, from the database's section list."""
    extra = case.extra_fields if isinstance(case.extra_fields, dict) else {}
    status_label = R.preventive_status(case)['label']
    detailed = config.get('max_detailed_items') or 0
    rows = []
    for section in config.get('sections') or []:
        title = section.get('title') or ''
        body = []
        if section.get('charges'):
            for c in data.get('charges') or []:
                number = ' '.join(p for p in (_text(c.get('section_number')), _text(c.get('subsection_code'))) if p)
                value = ' – '.join(p for p in (number, _text(c.get('section_title'))) if p)
                if value or _text(c.get('act_name')):
                    body.append(('row', _text(c.get('act_name')), value))
        entries = _entries(extra, data, section) if section.get('lists') else []
        if entries:
            label = section.get('item_label') or title
            if len(entries) <= detailed:
                for n, entry in enumerate(entries, 1):
                    heading = title if len(entries) == 1 else label.replace('{n}', str(n))
                    rows.append(('section', heading, ''))
                    rows += [('row', lbl, val) for lbl, val in entry]
                continue
            body += [('row', label.replace('{n}', str(n)), '; '.join(f'{lbl}: {val}' for lbl, val in entry))
                     for n, entry in enumerate(entries, 1)]
        if not body:
            body = _plain_rows(case, extra, section.get('rows'), status_label)
        if body:
            rows.append(('section', title, ''))
            rows += body
    return rows


def build_preventive_report_pdf(case, data, force_title, config):
    subtitle = (config.get('subtitle') or '').replace('{cr}', case.case_number or '—') \
        .replace('{station}', case.station_name or '—')
    return render_report_pdf(force_title, subtitle, preventive_report_rows(case, data, config))
