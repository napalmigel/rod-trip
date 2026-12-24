<!-- The parts catalogue (E with one in your hands): a car maker's booklet of about 1990, open at two pages, an order form laid over its edge. Left: the car, the chapters, the places in one of
them and what's in your car there. Right: what else goes there; a click ticks it off with a pencil. The form is the plan: what's ticked, what it comes to, ordered or looked for, a line at a time or all
of it. Two inks on paper, nothing that moves: read from a sofa, with the game running on behind it.
Data: 'BeamNGFishingBook' (lua/ge/extensions/beamngFishing/trip/book.lua's view); actions: beamngFishing_core.uiBook(what, arg). -->
<template>
  <div class="bk" @click.self="close" @contextmenu.prevent>
    <div v-if="b" class="bk-table" :style="{ zoom }">
      <!-- the left page: the car, and what it's made of -->
      <div class="bk-page left">
        <div class="bk-top">
          <div class="bk-over">Parts &amp; accessories</div>
          <h1 :class="{ long: String(b.name).length > 10 }"><small v-if="b.make">{{ b.make }}</small>{{ b.name }}</h1>
          <div class="bk-years">{{ [b.years, b.version].filter(Boolean).join(' · ') }}</div>
          <img v-if="b.pic && broken !== b.pic" class="bk-photo" :src="b.pic" @error="broken = b.pic" />
          <!-- (no picture of it: a drawing, as they did before there were any) -->
          <svg v-else class="bk-photo drawn" viewBox="0 0 372 208"><g fill="none" stroke="#2a2622" stroke-linejoin="round" stroke-linecap="round" transform="translate(36 158) scale(3 -3)">
            <path stroke-width="1.2" d="M12 7 L2 9 L1 16 L4 21 L24 23 L36 34 L62 34.5 L77 23.5 L97 21 L99 13 L98 8 L91 7 M73 7 L30 7" />
            <path stroke-width="0.6" d="M29 23.5 L37.5 31.8 L48 32 L48 23.5 Z M51 23.5 L51 32 L61 32 L71 23.8 Z M3 15 L97 15 M49.5 32 L49.5 9" />
            <g stroke-width="1.2"><circle cx="21" cy="7" r="9.2" /><circle cx="82" cy="7" r="9.2" /></g><g stroke-width="0.6"><circle cx="21" cy="7" r="4.6" /><circle cx="82" cy="7" r="4.6" /></g></g></svg>
        </div>
        <div class="bk-chaps">
          <button v-for="g in groups" :key="g.id" :class="{ on: g.id === chapter }" @click="turn(g)">{{ g.name }}<i v-if="g.places.some(p => p.plan)"></i></button>
        </div>
        <div class="bk-scroll">
          <button v-for="p in places" :key="p.id" class="bk-place" :class="{ on: p.id === b.place, bare: !p.now }" @click="ask('place', p.id)">
            <span class="nm">{{ p.name }}<em v-if="p.plan">{{ p.plan }}</em></span>
            <span class="now">{{ p.now || 'nothing there' }}<small v-if="p.words" :class="tone(p.level)">{{ p.words }}</small></span>
          </button>
        </div>
        <div class="bk-foot">
          <span>{{ b.car ? b.car.name + ', ' + b.car.where : 'You have none of these. As it left the works' }}</span>
          <button v-if="b.cars > 1" @click="ask('car')">Your other one</button>
        </div>
      </div>

      <!-- the right page: what goes there -->
      <div v-if="b.busy || b.nothing" class="bk-page right"><p class="pencil leaf">{{ b.busy ? 'Leafing through it …' : 'The pages are stuck together' }}</p></div>
      <div v-else class="bk-page right">
        <h2>{{ b.look || b.where }}<span v-if="looks.length">for a set of four</span></h2>
        <button v-if="b.look" class="bk-back" @click="ask('look', '')">‹ All wheels</button>

        <div v-if="looks.length && !b.look" class="bk-scroll looks">
          <button v-for="l in looks" :key="l.look" class="bk-opt" :class="{ in: l.on }" @click="ask('look', l.look)">
            <i class="box" :class="{ tick: l.ticked, none: !l.ticked }"></i>
            <span class="nm">{{ l.look }}<small>{{ [l.sizes, l.n > 1 ? l.n + ' kinds' : null, l.on ? 'on your car' : null].filter(Boolean).join(' · ') }}</small></span>
            <span class="pr one"><small v-if="l.n > 1">from</small>${{ l.from }}</span><i class="go">›</i>
          </button>
          <button v-if="b.more" class="bk-more" @click="ask('all')">{{ b.more }} more kinds of wheel</button>
        </div>

        <div v-else ref="list" class="bk-scroll" @scroll="seen">
          <div v-for="o in options" :key="o.id" class="bk-opt" :class="{ in: o.on, ticked: o.ticked }">
            <button class="row" @click="o.on ? null : ask('tick', o.id)">
              <i class="box" :class="{ tick: o.ticked, none: o.on }"></i>
              <span class="nm"><b class="t">{{ o.name }}</b><small v-if="line(o)">{{ line(o) }}</small><small v-if="o.also" class="warn">Your {{ o.also }} won't go with it</small></span>
              <span class="kg">{{ o.kg ? o.kg + ' kg' : '' }}</span>
              <span class="pr">${{ o.price }}</span>
            </button>
            <div v-if="o.ticked && !o.on" class="acts">
              <template v-if="o.state === 'ordered'"><span class="pencil">ordered</span></template>
              <template v-else>
                <button class="bk-btn" :disabled="!b.to || !!o.short || !b.own" @click="ask('order', o.id)">Order · ${{ o.price }}</button>
                <button class="bk-btn quiet" :class="{ on: o.state === 'wanted' }" @click="ask('want', o.id)">{{ o.state === 'wanted' ? 'Looking for it' : 'Look for it' }}</button>
                <small v-if="o.short && b.own">${{ o.short }} short</small>
              </template>
            </div>
          </div>
        </div>
      </div>

      <!-- the order form -->
      <div class="bk-form">
        <div class="hd"><b>Order form</b><span>No. {{ b.no }}</span></div>
        <div class="rows">
          <div v-for="r in rows" :key="r.id" class="r" :class="r.state">
            <button class="nm" @click="ask('place', r.id.split(':')[0])"><b class="t">{{ r.name }}</b><small>{{ r.where }}{{ r.count ? ', four' : '' }}{{ r.state ? ' · ' + STATE[r.state] : '' }}</small></button>
            <span>{{ r.state === 'in' ? '✓' : '$' + r.price }}</span>
            <button class="x" @click="ask('tick', r.id)">×</button>
          </div>
          <p v-if="!rows.length" class="pencil idle">Tick what you would have in it</p>
        </div>
        <dl v-if="rows.length">
          <dt>Still to get</dt><dd>${{ sheet.price }}</dd>
          <dt>Weight</dt><dd>{{ sheet.kg > 0 ? '+' : '' }}{{ sheet.kg }} kg</dd>
          <template v-if="b.hp"><dt>Power</dt><dd>{{ b.hp.was }} → {{ b.hp.now }} hp</dd></template>
        </dl>
        <template v-if="rows.length && b.own">
          <button v-if="b.to" class="to" :disabled="b.tos < 2" @click="ask('to')"><small>Fetch it at</small>{{ b.to.name }}<small>{{ b.to.text }}</small></button>
          <p v-else class="none">No stop ahead and no market known: nowhere to send it yet.</p>
        </template>
        <div v-if="sheet.left" class="btns">
          <button v-if="b.own" class="bk-btn" :disabled="!b.to || sheet.price > b.money" @click="ask('orderAll')">Order all · ${{ sheet.price }}</button>
          <button class="bk-btn quiet" @click="ask('wantAll')">Look for all of it</button>
        </div>
        <div v-if="orders.length" class="due">
          <div v-for="o in orders" :key="o.n" class="o"><span>{{ o.name }}<small>{{ o.line }}</small></span>
            <button @click="off(o)">{{ sure === o.n ? 'Sure? $' + o.back + ' back' : 'Call off' }}</button></div>
        </div>
        <div class="cash">You have ${{ b.money }}</div>
      </div>
      <div v-if="said" class="bk-said">{{ said }}</div>
    </div>
  </div>
</template>

<script setup>
import { ref, computed, onMounted, onUnmounted } from "vue"
import { useEvents } from "@/services/events"

const STATE = { in: "in the car", wanted: "looking for it" }
const events = useEvents()
const b = ref(null)
const said = ref(null)
const sure = ref(null)
const zoom = ref(1)
const broken = ref(null)          // (a picture that isn't there)
const list = ref(null)
let sayTimer = null, sureTimer = null, seenTimer = null

const arr = v => (Array.isArray(v) ? v : [])          // (an empty Lua table arrives as {})
const groups = computed(() => arr(b.value && b.value.groups).map(g => ({ ...g, places: arr(g.places) })))
const chapter = computed(() => { const g = groups.value.find(e => e.places.some(p => p.id === b.value.place)); return g && g.id })
const places = computed(() => { const g = groups.value.find(e => e.id === chapter.value); return g ? g.places : [] })
const looks = computed(() => arr(b.value && b.value.looks))
const options = computed(() => arr(b.value && b.value.options))
const sheet = computed(() => (b.value && b.value.sheet) || {})
const rows = computed(() => arr(sheet.value.rows).filter(r => r.state !== "ordered"))   // (those are under the line, with where they wait)
const orders = computed(() => arr(b.value && b.value.orders))

function lua(cmd) {
  if (window.bngApi && window.bngApi.engineLua) window.bngApi.engineLua(`if beamngFishing_core then ${cmd} end`)
}
const ask = (what, arg) => lua(`beamngFishing_core.uiBook(${JSON.stringify(what)}${arg === undefined ? "" : ", " + JSON.stringify(String(arg))})`)
const close = () => lua("beamngFishing_core.uiClose()")
const turn = g => ask("place", g.places[0].id)
const line = o => [o.on ? "in it now" + (o.words ? ", " + o.words : "") : null, o.does, o.needs ? "needs the " + o.needs + " first" : null].filter(Boolean).join(" · ")
const tone = level => (level === undefined || level === null ? "" : level < 0.35 ? "bad" : level < 0.6 ? "low" : "")

// (what each part changes is worked out for the rows in sight only: a mod may have hundreds)
function seen() {
  clearTimeout(seenTimer)
  seenTimer = setTimeout(() => {
    const el = list.value
    if (!el) return
    const top = el.getBoundingClientRect().top
    const i = [...el.children].findIndex(c => c.getBoundingClientRect().bottom > top)
    ask("from", i + 1)
  }, 250)
}

// (an order called off costs the van: asked twice)
function off(o) {
  if (sure.value !== o.n) {
    sure.value = o.n
    clearTimeout(sureTimer)
    sureTimer = setTimeout(() => { sure.value = null }, 3500)
    return
  }
  sure.value = null
  ask("off", o.n)
}

events.on("BeamNGFishingBook", data => {
  if (data && data.said) {
    said.value = data.said
    clearTimeout(sayTimer)
    sayTimer = setTimeout(() => { said.value = null }, 4500)
  }
  b.value = data
})

const fit = () => { zoom.value = Math.max(0.55, Math.min(2.6, window.innerHeight / 1000, window.innerWidth / 1640)) }
const onKey = e => { if (e.key === "Escape" || e.code === "KeyE") { e.preventDefault(); close() } }
onMounted(() => {
  window.addEventListener("keydown", onKey)
  window.addEventListener("resize", fit)
  fit()
  lua("beamngFishing_core.bookOpened(true)")
})
onUnmounted(() => {
  clearTimeout(sayTimer)
  clearTimeout(sureTimer)
  clearTimeout(seenTimer)
  window.removeEventListener("keydown", onKey)
  window.removeEventListener("resize", fit)
  lua("beamngFishing_core.bookOpened(false)")
})
</script>

<style scoped lang="scss">
$ink: #2a2622;
$pale: rgba(42, 38, 34, 0.62);
$rule: rgba(42, 38, 34, 0.18);
$red: #b23a1c;
$paper: url("/ui/modules/apps/BeamNGFishingHud/textures/paper.webp");
$head: Overpass, var(--fnt-defs);
$pencil: "Segoe Print", "Bradley Hand", "Comic Neue", cursive;

.bk { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; background: radial-gradient(rgba(0, 0, 0, 0.30), rgba(0, 0, 0, 0.62)); font: 400 18px/1.32 var(--fnt-defs); color: $ink; user-select: none; }
button { font: inherit; color: inherit; border: 0; background: none; padding: 0; margin: 0; cursor: pointer; text-align: left; &:disabled { cursor: default; } }
.t { display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; overflow: hidden; font-weight: inherit; }
small { display: block; font-size: 15px; line-height: 1.3; color: $pale; font-weight: 400; }
h1, h2, h3, p, dl, dd { margin: 0; }

.bk-table { position: relative; display: flex; width: 1500px; height: 880px; filter: drop-shadow(0 26px 40px rgba(0, 0, 0, 0.55)); }

/* the booklet: cream paper, browner at its edges, darker into the fold */
.bk-page { position: relative; box-sizing: border-box; width: 600px; height: 100%; display: flex; flex-direction: column; padding: 38px 40px 26px; background-color: #e7dfcb; background-image: $paper; background-size: 420px; background-blend-mode: soft-light;
  &::before { content: ""; position: absolute; inset: 0; pointer-events: none; }
  &.left { border-radius: 5px 0 0 5px; &::before { background: linear-gradient(90deg, rgba(110, 78, 36, 0.20), transparent 5%, transparent 86%, rgba(40, 28, 14, 0.30)); } }
  &.right { &::before { background: linear-gradient(90deg, rgba(40, 28, 14, 0.34), transparent 11%, transparent 95%, rgba(110, 78, 36, 0.18)); } }
  > * { position: relative; } }

.bk-top { height: 196px; }
.bk-over { font: 700 13px/1 $head; letter-spacing: 0.13em; text-transform: uppercase; color: $red; }
.bk-photo.drawn { filter: none; background: rgba(42, 38, 34, 0.07); }
.bk-top h1 { margin-top: 16px; width: 214px; font: 800 42px/1 $head; letter-spacing: -0.02em; overflow-wrap: anywhere; display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 3; overflow: hidden; &.long { font-size: 27px; line-height: 1.08; } small { font: 400 23px/1.2 $head; letter-spacing: 0; color: $ink; } }
.bk-years { margin-top: 9px; color: $pale; }
.bk-photo { position: absolute; right: -40px; top: -38px; width: 372px; height: 208px; object-fit: cover; mix-blend-mode: multiply; filter: grayscale(1) contrast(1.15) brightness(2.1) sepia(0.3); }

.bk-chaps { display: flex; gap: 22px; padding-bottom: 9px; border-bottom: 3px solid $ink;
  button { position: relative; font: 700 19px/1.2 $head; color: $pale; &:hover { color: $ink; } &.on { color: $red; }
    i { position: absolute; right: -9px; top: 2px; width: 6px; height: 6px; border-radius: 50%; background: #4d5a78; } } }
.bk-scroll { flex: 1; min-height: 0; overflow-y: auto; margin-right: -14px; padding-right: 14px; scrollbar-width: thin; scrollbar-color: rgba(42, 38, 34, 0.3) transparent; }

.bk-page.left .bk-scroll { margin-left: -14px; }
.bk-place { display: flex; width: 100%; gap: 16px; align-items: baseline; padding: 9px 10px 8px 14px; border-bottom: 1px solid $rule;
  &:hover { background: rgba(255, 255, 255, 0.28); }
  &.on { background: rgba(178, 58, 28, 0.11); box-shadow: inset 4px 0 $red; }
  .nm { flex: 0 0 184px; font-weight: 700; em { display: block; font: 400 15px/1.35 $pencil; color: #3f4b68; } }
  .now { flex: 1; min-width: 0; overflow-wrap: anywhere; small { &.low { color: #8a5a12; } &.bad { color: $red; } } }
  &.bare .now { color: $pale; font-style: italic; } }
.bk-foot { display: flex; justify-content: space-between; gap: 16px; padding-top: 12px; font-size: 15px; color: $pale; button { text-decoration: underline; &:hover { color: $ink; } } }

.bk-page.right { padding: 38px 66px 26px 48px;
  h2 { display: flex; align-items: baseline; justify-content: space-between; font: 800 32px/1.1 $head; padding-bottom: 12px; border-bottom: 3px solid $ink; span { font: 400 16px/1 var(--fnt-defs); color: $pale; } }
  }
.bk-back { flex: none; padding: 11px 0; border-bottom: 1px solid $rule; font-size: 16px; color: $pale; &:hover { color: $ink; } }

.bk-opt { display: block; width: 100%; border-bottom: 1px solid $rule;
  .row, &:is(button) { display: flex; width: 100%; gap: 14px; align-items: flex-start; padding: 11px 0 10px; }
  .row:hover, &:is(button):hover { background: rgba(255, 255, 255, 0.28); }
  .nm { flex: 1; min-width: 0; font-weight: 700; overflow-wrap: anywhere; }
  .kg { flex: 0 0 66px; text-align: right; color: $pale; }
  .pr { flex: 0 0 74px; text-align: right; font-weight: 700; small { font-size: 14px; } &.one { flex-basis: 110px; small { display: inline; margin-right: 7px; } } }
  .go { flex: none; margin: -3px 0 0 -4px; font: 400 24px/1 $head; color: $pale; }
  .warn { color: $red; }
  &.in { .row { cursor: default; &:hover { background: none; } } .nm { font-weight: 400; } }
  .acts { display: flex; align-items: center; gap: 10px; padding: 0 0 13px 38px; } }
.box { position: relative; flex: none; width: 20px; height: 20px; margin-top: 1px; box-sizing: border-box; border: 1.5px solid $ink; border-radius: 2px;
  &.none { visibility: hidden; }
  &.tick::after { content: ""; position: absolute; left: 4px; top: -9px; width: 10px; height: 21px; border: solid #3f4b68; border-width: 0 3.5px 3px 0; border-radius: 2px; transform: rotate(38deg) skewY(8deg); } }
.bk-more { padding: 13px 0; color: $pale; text-decoration: underline; &:hover { color: $ink; } }

.bk-btn { padding: 8px 15px 7px; border-radius: 3px; background: $red; color: #f7f0df; font-weight: 700; text-align: center; &:hover { background: #cb4826; }
  &.quiet { background: none; color: $ink; box-shadow: inset 0 0 0 1.5px $ink; &:hover { background: rgba(255, 255, 255, 0.4); } &.on { box-shadow: inset 0 0 0 1.5px #3f4b68; color: #3f4b68; background: rgba(63, 75, 104, 0.12); } }
  &:disabled { background: rgba(42, 38, 34, 0.14); color: $pale; } }
.leaf { margin: 46% auto 0; }
.pencil { font: 400 17px/1.4 $pencil; color: #3f4b68; }

/* the form: thinner, yellower paper, laid over the edge a little askew */
.bk-form { position: absolute; right: 0; top: 46px; width: 334px; box-sizing: border-box; max-height: 800px; display: flex; flex-direction: column; padding: 22px 24px 18px; transform: rotate(0.6deg);
  background-color: #efe3ae; background-image: $paper; background-size: 340px; background-blend-mode: soft-light; box-shadow: -3px 5px 14px rgba(40, 28, 14, 0.36);
  .hd { display: flex; justify-content: space-between; align-items: baseline; padding-bottom: 8px; border-bottom: 2px solid $ink; b { font: 800 23px/1 $head; } span { font-size: 15px; color: $red; } }
  .rows { flex: 0 1 auto; min-height: 52px; overflow-y: auto; scrollbar-width: thin; scrollbar-color: rgba(42, 38, 34, 0.3) transparent; }
  .r { display: flex; gap: 10px; align-items: flex-start; padding: 8px 0 7px; border-bottom: 1px solid $rule; .nm { flex: 1; min-width: 0; font-weight: 700; line-height: 1.22; &:hover { color: $red; } }
    > span { font-weight: 700; } .x { width: 16px; font-size: 20px; line-height: 1.05; color: $pale; &:hover { color: $red; } }
    &.in { .nm, > span { font-weight: 400; } } }
  .idle { padding: 16px 0 12px; }
  dl { display: grid; grid-template-columns: 1fr auto; gap: 3px 10px; padding: 11px 0 4px; dt { color: $pale; } dd { text-align: right; font-weight: 700; } }
  .to { margin-top: 10px; padding: 8px 12px; font-weight: 700; border: 1.5px dashed rgba(42, 38, 34, 0.45); border-radius: 3px; &:not(:disabled):hover { background: rgba(255, 255, 255, 0.35); } }
  .none { margin-top: 10px; font-size: 15px; color: $pale; }
  .btns { display: grid; gap: 8px; margin-top: 12px; }
  .due { margin-top: 14px; padding-top: 6px; border-top: 2px solid $ink; .o { display: flex; gap: 10px; align-items: flex-start; padding: 6px 0; span { flex: 1; min-width: 0; line-height: 1.22; } button { flex: none; font-size: 15px; text-decoration: underline; color: $pale; &:hover { color: $red; } } } }
  .cash { margin-top: 12px; font-size: 16px; color: $pale; } }

.bk-said { position: absolute; left: 600px; bottom: -18px; transform: translateX(-50%); padding: 12px 22px; border-radius: 4px; background: $ink; color: #f3ead6; }
</style>
