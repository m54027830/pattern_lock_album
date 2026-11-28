"""Render the same localized instructions, screen excerpts and tap targets as the app."""
import base64
import html
import json
from pathlib import Path

APP = Path(__file__).resolve().parents[2] / 'patternlock'
STEPS = json.loads((APP / 'Settings/ShortcutGuideSteps.json').read_text())
COPY = json.loads((APP / 'ShortcutGuide.xcstrings').read_text())['strings']
TITLE = json.loads((APP / 'Localizable.xcstrings').read_text())['strings']['Set up a named shortcut']
ASSETS = APP / 'Assets.xcassets/ShortcutGuide'


def image_source(step_id):
    data = (ASSETS / (step_id + '.imageset') / 'Control.png').read_bytes()
    return 'data:image/png;base64,' + base64.b64encode(data).decode('ascii')


IMAGES = {step['id']: image_source(step['id']) for step in STEPS}


def localized(entry, lang):
    return html.escape(entry['localizations'][lang]['stringUnit']['value'])


def guide_link(lang):
    return f'<a href="manual.html#named-shortcut">{localized(TITLE, lang)}</a>'


def screenshot(step):
    image = IMAGES[step['id']]
    width, height = step['width'], step['height']
    rings = []
    for ring in step['rings']:
        rx, ry = ring['width'] / 2, ring['height'] / 2
        ellipse = f'cx="{ring["x"] + rx}" cy="{ring["y"] + ry}" rx="{rx}" ry="{ry}"'
        rings.extend(f'<ellipse {ellipse} class="{style}"/>' for style in ('ring-edge', 'ring'))
    return (f'<div class="shortcut-shot" aria-hidden="true">'
            f'<img class="shortcut-control" data-step="{step["id"]}" src="{image}" alt="" '
            f'width="{width}" height="{height}" loading="lazy" decoding="async">'
            f'<svg viewBox="0 0 {width} {height}" focusable="false">{"".join(rings)}</svg></div>')


def render_guide(lang):
    def copy(key):
        return localized(COPY[key], lang)

    items = []
    for step in STEPS:
        key = step['id']
        items.append(f'<li><h4>{copy(key + ".title")}</h4><p>{copy(key + ".body")}</p>{screenshot(step)}</li>')
    return (f'<section class="shortcut-guide" id="named-shortcut" aria-labelledby="named-shortcut-title">'
            f'<h3 id="named-shortcut-title">{localized(TITLE, lang)}</h3>'
            f'<p>{copy("web.start")} {copy("export.note")}</p><p>{copy("screens.note")}</p><ol>{"".join(items)}</ol>'
            f'<p>{copy("original.note")}</p></section>')
