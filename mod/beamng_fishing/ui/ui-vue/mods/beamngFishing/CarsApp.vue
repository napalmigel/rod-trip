<!-- The phone's Cars (on the road only): Used ones that stand somewhere near, New ones that are ordered here and come to your next stop, and Yours, to be sold. A tap opens a car's own page: its picture,
what state it is in, a bar each, what it costs, where it stands. A used one is paid for at the car. Data: phone.trip.cars (lua/ge/extensions/beamngFishing/trip/carshop.lua's view); what's pressed goes to
beamngFishing_core.uiTrip(what, arg). The pictures are the game's own of each version. The looks it shares with the phone are said again here: Phone.vue's are scoped. -->
<template>
  <!-- one car -->
  <div v-if="one" class="cr one">
    <button class="cr-up" @click="id = null"><svg viewBox="0 0 12 20"><path d="M10 2 L2 10 L10 18" /></svg>All cars</button>
    <div class="cr-pic big"><img :src="one.pic" /><b v-if="one.tag" class="cr-tag">{{ one.tag }}</b></div>
    <h2>{{ one.name }}<small>{{ one.sub }}</small></h2>
    <div class="cr-sum" :class="{ about: one.kind === 'mine' && !one.offer }"><b>${{ num(one.offer ? one.offer.price : one.price) }}</b><small v-if="one.kind === 'mine'">{{ one.offer ? 'Value $' + num(one.price) : one.asks ? 'Asking price' : 'Value' }}</small><small v-if="one.short" class="miss">${{ num(one.short) }} short</small><small v-if="one.kind === 'used'" class="at">{{ one.at }}<br />{{ one.here ? 'Here' : one.d }}</small></div>
    <button v-if="one.kind === 'used' && !one.here" class="cr-btn main" @click="$emit('do', 'carway', one.id)">Set route</button>
    <button v-if="one.offer" class="cr-btn main" @click="twice(one.id, () => $emit('do', 'carsell', one.id))">{{ (asked === one.id ? 'Confirm sale · $' : 'Sell · $') + num(one.offer.price) }}</button>
    <div class="cr-card">
      <div v-for="b in arr(one.bars)" :key="b.k" class="cr-lv"><span>{{ b.k }}</span><i><u :style="bar(b.v)"></u></i></div>
      <div class="cr-facts" :class="{ first: !arr(one.bars).length }"><span v-for="f in arr(one.facts)" :key="f.k"><b>{{ f.v }}</b>{{ f.k }}</span></div>
    </div>
    <!-- what can be done -->
    <p v-if="one.kind === 'used'" class="cr-note">Pay at the car</p>
    <template v-else-if="one.kind === 'new'">
      <button class="cr-btn main" :disabled="!!one.short || !!shop.waits || !shop.next" @click="twice(one.id, () => $emit('do', 'carorder', one.id))">{{ asked === one.id ? 'Confirm · $' + num(one.price) : 'Order' }}</button>
      <p class="cr-note">{{ shop.waits ? 'On order: ' + shop.waits : shop.next ? 'Delivery: ' + shop.next + ' · full tank' : 'Needs: a next stop' }}</p>
    </template>
    <template v-else>
      <p v-if="one.offer" class="cr-note">Buyer: {{ one.offer.from }} · {{ one.offer.till }}</p>
      <button v-if="one.now" class="cr-btn" :class="{ main: !one.offer }" @click="twice(one.id + 'now', () => $emit('do', 'cardeal', one.id))">{{ (asked === one.id + 'now' ? 'Confirm sale · $' : 'Sell here · $') + num(one.now) }}</button>
      <button v-if="!one.offer" class="cr-btn" @click="$emit('do', one.asks ? 'carkeep' : 'carask', one.id)">{{ one.asks ? 'Remove listing' : 'List · $' + num(one.price) }}</button>
      <p v-if="!one.offer" class="cr-note">{{ one.asks ? 'Listed · offer in 1–2 h' : 'Offers in 1–2 h' }}</p>
    </template>
  </div>

  <!-- the list -->
  <div v-else class="cr">
    <div class="cr-tabs"><button v-for="t in TABS" :key="t.id" :class="{ on: tab === t.id }" @click="tab = t.id">{{ t.name }}<i v-if="t.id === 'mine' && offers">{{ offers }}</i></button></div>
    <button v-for="c in shown" :key="c.id" class="cr-li" :class="{ poor: c.short }" @click="id = c.id">
      <span class="cr-pic"><img :src="c.pic" /><b v-if="c.tag" class="cr-tag">{{ c.tag }}</b></span>
      <span class="cr-t"><b class="cr-n">{{ c.name }}</b><small>{{ c.sub }}</small><i v-if="c.whole !== undefined" class="cr-whole"><u :style="bar(c.whole)"></u></i>
        <span class="cr-foot"><b>${{ num(c.offer ? c.offer.price : c.price) }}</b><small>{{ c.kind === 'used' ? (c.here ? 'Here' : c.d) : c.kind === 'new' ? '' : c.offer ? 'Offer' : c.asks ? 'Listed' : c.line }}</small></span></span>
    </button>
    <p v-if="!shown.length" class="cr-note">{{ tab === 'new' && shop.reads ? 'Loading' : tab === 'used' ? 'None nearby' : 'None' }}</p>
    <p v-else-if="tab === 'new' && shop.next" class="cr-note">Delivery: {{ shop.next }}</p>
  </div>
</template>

<script setup>
import { ref, computed, onUnmounted } from "vue"

const TABS = [{ id: "used", name: "Used" }, { id: "new", name: "New" }, { id: "mine", name: "Yours" }]
const props = defineProps({ trip: { type: Object, default: null } })
const emit = defineEmits(["do"])

const arr = v => (Array.isArray(v) ? v : [])          // (an empty Lua table arrives as {})
const num = n => String(Math.round(n || 0)).replace(/\B(?=(\d{3})+$)/g, " ")
const bar = v => ({ width: Math.max(3, 100 * v) + "%", background: `hsl(${Math.round(115 * v)}, 60%, 48%)` })      // (as the backpack's: green to red)
const shop = computed(() => (props.trip && props.trip.cars) || {})
const cars = computed(() => arr(shop.value.list))
const tab = ref("used")
const id = ref(null)
const one = computed(() => cars.value.find(c => c.id === id.value) || null)
const shown = computed(() => cars.value.filter(c => c.kind === tab.value))
const offers = computed(() => cars.value.filter(c => c.offer).length)

// what can't be taken back is asked for twice
const asked = ref(null)
let timer = null
function twice(what, go) {
  if (asked.value === what) { asked.value = null; go(); return }
  asked.value = what
  clearTimeout(timer)
  timer = setTimeout(() => { asked.value = null }, 4000)
}
onUnmounted(() => clearTimeout(timer))
</script>

<style scoped lang="scss">
$orange: var(--bng-orange-500);
$green: #6fd08c;
$dim: rgba(235, 238, 245, 0.56);
$card: #1d1f23;
$rule: rgba(255, 255, 255, 0.08);
$head: Overpass, var(--fnt-defs);

button { font: inherit; color: inherit; border: 0; background: none; padding: 0; cursor: pointer; text-align: inherit; &:disabled { cursor: default; opacity: 0.45; } }
small { display: block; font-size: 13.5px; line-height: 1.35; color: $dim; font-weight: 400; &.miss { color: #ff9b8f; } }

.cr-tabs { display: flex; padding: 4px; margin-bottom: 12px; border-radius: 16px; background: $card;
  button { position: relative; flex: 1; padding: 10px 0; border-radius: 12px; text-align: center; font-weight: 600; color: $dim; &:hover { color: #fff; } &.on { background: $orange; color: #fff; } }
  i { display: inline-block; min-width: 18px; margin-left: 7px; border-radius: 9px; background: #fff; color: #c2500a; font: 800 13px/18px $head; text-align: center; } }

/* a car in the list: its picture, what it is, what it costs */
.cr-li { display: flex; gap: 13px; width: 100%; box-sizing: border-box; padding: 10px; margin-bottom: 10px; border-radius: 20px; background: $card; &:hover { background: #26292e; } }
.cr-pic { position: relative; flex: none; width: 124px; height: 96px; border-radius: 13px; overflow: hidden; background: #2a2d33; img { width: 100%; height: 100%; object-fit: cover; }
  &.big { width: 100%; height: 178px; border-radius: 22px; } }
.cr-tag { position: absolute; left: 7px; top: 7px; padding: 3px 9px; border-radius: 10px; font: 600 12.5px/1.3 var(--fnt-defs); color: #fff; background: rgba(12, 13, 15, 0.78); }
.cr-t { flex: 1; min-width: 0; display: flex; flex-direction: column; font-weight: 600; line-height: 1.28; }
.cr-n { font-size: 16.5px; font-weight: 600; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.cr-whole { display: block; height: 6px; margin-top: 9px; border-radius: 3px; overflow: hidden; background: rgba(255, 255, 255, 0.1); u { display: block; height: 100%; border-radius: 3px; } }
.cr-foot { display: flex; align-items: baseline; justify-content: space-between; margin-top: auto; > b { font: 800 21px/1.1 $head; } }
.poor .cr-foot > b { color: $dim; }

/* its own page */
.cr-up { display: flex; align-items: center; gap: 6px; margin: -4px 4px 10px; font-size: 15px; font-weight: 500; color: $dim; svg { width: 8px; height: 14px; } path { fill: none; stroke: currentColor; stroke-width: 2.6; stroke-linecap: round; stroke-linejoin: round; }
  &:hover { color: #fff; } }
h2 { margin: 14px 4px 0; font: 800 27px/1.15 $head; small { margin-top: 3px; font: 400 14.5px/1.35 var(--fnt-defs); } }
.cr-sum { display: flex; align-items: baseline; gap: 12px; margin: 8px 4px 12px; b { font: 800 34px/1.1 $head; color: $green; } &.about b { color: #f3f4f6; } .at { margin-left: auto; text-align: right; } }
.cr-card { padding: 15px 17px; margin-bottom: 12px; border-radius: 22px; background: $card; font-size: 15px; }
.cr-lv { display: flex; align-items: center; gap: 12px; padding: 5px 0; span { width: 96px; } i { flex: 1; height: 8px; border-radius: 4px; overflow: hidden; background: rgba(255, 255, 255, 0.1); } u { display: block; height: 100%; border-radius: 4px; } }
.cr-facts { display: grid; grid-template-columns: repeat(3, 1fr); gap: 10px 8px; margin-top: 13px; padding-top: 13px; border-top: 1px solid $rule; font-size: 13px; color: $dim; b { display: block; font: 600 15px/1.3 var(--fnt-defs); color: #f3f4f6; }
  &.first { margin-top: 0; padding-top: 0; border: 0; } }
.cr-btn { display: block; width: 100%; box-sizing: border-box; margin-bottom: 10px; padding: 13px; border-radius: 15px; text-align: center; font-weight: 600; background: rgba(255, 255, 255, 0.1);
  &:hover:not(:disabled) { background: rgba(255, 255, 255, 0.18); } &.main { background: $orange; &:hover:not(:disabled) { background: var(--bng-orange-b400); } } }
.cr-note { margin: 4px 6px 14px; font-size: 14px; line-height: 1.42; color: $dim; }
</style>
