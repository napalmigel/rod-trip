"""An app of the phone's drawn in the phone: its template and style put into Phone.vue's frame, for vue_shot.py: python tools/dev/phone_draft.py CarsApp out.vue Title (then vue_shot.py out.vue data.json out.png 520x920; data: { "DATA": phone.trip, "click": [...] })"""
import re, sys, pathlib
U = pathlib.Path('mod/beamng_fishing/ui/ui-vue/mods/beamngFishing'); app, to, title = sys.argv[1:4]
a, p = (U / f'{app}.vue').read_text(encoding='utf-8'), (U / 'Phone.vue').read_text(encoding='utf-8')
part = lambda s, t: re.search(rf'<{t}[^>]*>\n(.*)\n</{t}>', s, re.S)[1]
tpl, script, style, frame = part(a, 'template'), part(a, 'script'), part(a, 'style'), part(p, 'style')
names = dict(re.findall(r'^\$([\w-]+):\s*(.+?);', frame, re.M))
style = '\n'.join(l for l in style.splitlines() if not re.match(r'^\$[\w-]+:', l) or l.split(':')[0][1:] not in names)
style = re.sub(r'^(button|small) \{.*$', '', style, flags=re.M) if False else style
script = re.sub(r'^import .*$', '', script, flags=re.M)
script = re.sub(r'const props = defineProps\(.*\)', 'const props = Vue.reactive({ trip: null })\nuseEvents().on("DATA", d => { props.trip = d })', script)
script = re.sub(r'const emit = defineEmits\(.*\)', 'const emit = (n, ...x) => window.bngApi.engineLua(n + " " + x.join(" "))', script)
tpl = tpl.replace('$emit(', 'emit(')
html = f'''<div class="ph-screen"><div class="ph out" style="zoom:1.05;transition:none;transform:none"><i class="ph-side a"></i><i class="ph-side b"></i><i class="ph-side c"></i><div class="ph-glass">
<div class="ph-status"><b>14:20</b><i class="ph-isle"></i><span>24°</span><b class="ph-cash">$1195</b></div>
<div class="ph-page"><button class="ph-back"><svg viewBox="0 0 12 20"><path d="M10 2 L2 10 L10 18" /></svg>Home</button><h1>{title}</h1>
{tpl}
</div></div></div></div>'''
pathlib.Path(to).write_text(f'<template>\n{html}\n</template>\n\n<script setup>\n{script}\n</script>\n\n<style scoped lang="scss">\n{frame}\n{style}\n</style>\n', encoding='utf-8')
