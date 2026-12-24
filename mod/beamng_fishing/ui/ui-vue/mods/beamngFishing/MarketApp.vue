<!-- The phone's Market: Sell (all of yours within reach that brings money, fish first), Buy (the goods, on their shelves) and Orders (what the buyers want today, and the way). Away from a market the
lists are the same with their prices, the buttons shut, and a line says where to go. Data: phone.trade (lua/ge/extensions/beamngFishing/bag.lua's trade(), its rules: trade.lua) and phone.markets;
actions: beamngFishing_core's uiMove(.., 'shop'), uiSellAll, uiBuy, uiGpsMarket. The looks it shares with the phone are said again here: Phone.vue's are scoped. -->
<template>
  <div class="mk">
    <div class="mk-tabs"><button v-for="t in TABS" :key="t" :class="{ on: tab === t }" @click="tab = t">{{ t }}</button></div>

    <!-- where you are with it -->
    <div v-if="tab !== 'Orders' && line" class="mk-card mk-at">
      <i class="mk-dot" :class="{ on: line.open }"></i>
      <span class="mk-t">{{ line.text }}<small v-if="line.more">{{ line.more }}</small></span>
      <div v-if="!line.open" class="mk-way">
        <button v-if="line.way && markets[0] && markets[0].gps" class="mk-btn" @click="$emit('call', `uiGpsMarket(${quoted(markets[0].id)})`)">Directions</button>
        <button class="mk-link" @click="$emit('settings')">or anywhere: Settings</button>
      </div>
    </div>

    <template v-if="tab === 'Sell'">
      <template v-for="g in selling" :key="g.name">
        <div class="mk-lab"><span>{{ g.name }}</span>
          <button v-if="g.all && g.all.n > 1" class="mk-go" @click="$emit('call', 'uiSellAll(false)')">Sell all fish ${{ g.all.value }}</button></div>
        <div class="mk-list">
          <div v-for="e in g.items" :key="e.src + e.id" class="mk-li">
            <img :src="pic(e.icon)" />
            <span class="mk-t">{{ e.name }}<template v-if="e.count"> ×{{ e.count }}</template><small>{{ note(e) }}</small></span>
            <button class="mk-go" :class="{ ask: asked === e.src + e.id }" :disabled="!e.sell" @click="sell(e)">{{ asked === e.src + e.id ? 'Sure?' : (e.sell ? 'Sell $' : '$') + e.price }}</button>
          </div>
        </div>
      </template>
      <p v-if="!selling.length" class="mk-note">Nothing within reach that sells. Fish does, parts and finds do, and your own gear: in your backpack, in a container or a car you stand at, on the ground round you.</p>
    </template>

    <template v-else-if="tab === 'Buy'">
      <template v-for="g in arr(trade.shelves)" :key="g.name">
        <div class="mk-lab"><span>{{ g.name }}</span></div>
        <div class="mk-list">
          <div v-for="e in arr(g.items)" :key="e.kind + e.id" class="mk-li" :class="{ poor: e.short }">
            <img :src="pic(e.icon)" />
            <span class="mk-t">{{ e.name }}<template v-if="e.count"> ×{{ e.count }}</template><small :class="{ miss: e.short }">{{ e.short ? '$' + e.short + ' short' : e.desc }}</small></span>
            <button class="mk-go" :disabled="!!(e.short || e.shut)" @click="buy(e)">{{ e.short || e.shut ? '$' : 'Buy $' }}{{ e.price }}</button>
          </div>
        </div>
      </template>
    </template>

    <template v-else>
      <p v-if="!markets.length" class="mk-note">{{ searching ? 'Looking for buyers near you…' : 'No buyers known yet. Fish somewhere and one turns up near you.' }}</p>
      <div v-for="m in markets" :key="m.id" class="mk-card">
        <div class="mk-row"><span class="mk-t big">{{ m.name }}<small>{{ [m.label, m.town].filter(Boolean).join(' · ') }}</small></span><span class="mk-chip" :class="{ on: m.at }">{{ m.where }}</span></div>
        <div v-if="m.orders.length" class="mk-want">Wanted today</div>
        <div v-for="(o, k) in m.orders" :key="k" class="mk-order" :class="{ done: o.got >= o.count }">
          <img :src="pic('fish_' + o.species)" /><span class="mk-t">{{ o.name }}<small>{{ o.grade }} or better · pays ×{{ o.mult.toFixed(1) }}</small></span>
          <span class="mk-dots"><i v-for="n in o.count" :key="n" :class="{ on: n <= o.got }"></i></span>
        </div>
        <button v-if="m.gps && !m.at" class="mk-btn" @click="$emit('call', `uiGpsMarket(${quoted(m.id)})`)">Directions<template v-if="m.fish && m.worth > 0"> · your fish brings ${{ m.worth }}</template></button>
      </div>
      <p class="mk-note">Orders change at midnight. A fish caught 5 km or more away fetches 15 % more.</p>
    </template>
  </div>
</template>

<script setup>
import { ref, computed, onUnmounted } from "vue"

const ICONS = "/ui/modules/apps/BeamNGFishingHud/icons/"
const TABS = ["Sell", "Buy", "Orders"]
const props = defineProps({ phone: { type: Object, default: null }, searching: { type: Boolean, default: false } })
const emit = defineEmits(["call", "settings"])

const arr = v => (Array.isArray(v) ? v : [])          // (an empty Lua table arrives as {})
const pic = icon => ICONS + icon + ".png"
const quoted = s => "'" + String(s).replace(/\\/g, "\\\\").replace(/'/g, "\\'") + "'"

const tab = ref("Sell")
const trade = computed(() => (props.phone && props.phone.trade) || {})
const line = computed(() => trade.value.line)
const markets = computed(() => arr(props.phone && props.phone.markets).map(m => ({ ...m, orders: arr(m.orders) })))
const selling = computed(() => {
  const s = trade.value.sell || {}
  return [{ name: "Fish", items: arr(s.fish), all: s.all }, { name: "Parts and finds", items: arr(s.more) }, { name: "Your gear", items: arr(s.gear) }].filter(g => g.items.length)
})
const note = e => [e.weight, e.grade, e.state, e.why || (e.order ? "wanted today" : e.away ? "+15 % from afar" : "")].filter(Boolean).join(" · ")

// your own gear is asked twice about: a jack sold by a slip is a road ended
const asked = ref(null)
let timer = null
function sell(e) {
  const id = e.src + e.id
  if (e.group === "gear" && asked.value !== id) {
    asked.value = id
    clearTimeout(timer)
    timer = setTimeout(() => { asked.value = null }, 3500)
    return
  }
  asked.value = null
  emit("call", `uiMove(${quoted(e.src)}, ${quoted(e.id)}, 'shop')`)
}
const buy = e => emit("call", `uiBuy(${quoted(e.kind)}, ${e.kind === "cooler" ? e.id : quoted(e.id)}, 'bag')`)
onUnmounted(() => clearTimeout(timer))
</script>

<style scoped lang="scss">
$orange: var(--bng-orange-500);
$green: #6fd08c;
$dim: rgba(235, 238, 245, 0.56);
$card: #1d1f23;
$rule: rgba(255, 255, 255, 0.08);

button { font: inherit; color: inherit; border: 0; background: none; padding: 0; cursor: pointer; text-align: inherit; }
small { display: block; font-size: 13.5px; line-height: 1.35; color: $dim; font-weight: 400; }

.mk-tabs { display: flex; padding: 4px; margin-bottom: 12px; border-radius: 16px; background: $card;
  button { flex: 1; padding: 10px 0; border-radius: 12px; text-align: center; font-weight: 600; color: $dim; &:hover { color: #fff; } &.on { background: $orange; color: #fff; } } }
.mk-card { background: $card; border-radius: 22px; padding: 16px; margin-bottom: 12px; }
.mk-at { display: flex; flex-wrap: wrap; align-items: flex-start; gap: 0 11px; padding: 13px 16px; .mk-t { font-size: 16px; } }
.mk-dot { flex: none; width: 10px; height: 10px; margin-top: 6px; border-radius: 50%; background: rgba(255, 255, 255, 0.28); &.on { background: $green; } }
.mk-way { flex-basis: 100%; }
.mk-t { flex: 1; min-width: 0; font-weight: 600; line-height: 1.28; &.big { font-size: 18px; } }
.mk-btn { display: block; width: 100%; box-sizing: border-box; margin-top: 10px; padding: 12px; border-radius: 15px; text-align: center; font-weight: 600; background: rgba(255, 255, 255, 0.1);
  &:hover { background: rgba(255, 255, 255, 0.18); } }
.mk-link { display: block; margin: 10px auto 0; font-size: 14px; color: $dim; &:hover { color: #fff; } }
.mk-lab { display: flex; align-items: center; justify-content: space-between; min-height: 33px; margin: 14px 6px 8px; font-size: 13.5px; font-weight: 600; color: $dim; }
.mk-list { border-radius: 20px; overflow: hidden; background: $card; margin-bottom: 12px; }
.mk-li { display: flex; align-items: center; gap: 12px; min-height: 44px; padding: 9px 14px 9px 12px; & + & { border-top: 1px solid $rule; }
  > img { flex: none; width: 52px; height: 42px; object-fit: contain; }
  small { display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; overflow: hidden; &.miss { color: #ff9b8f; } }
  &.poor > img { opacity: 0.45; } }
.mk-go { flex: none; min-width: 44px; padding: 8px 13px; border-radius: 14px; font-size: 14px; font-weight: 600; text-align: center; color: #a5e8ba; background: rgba(111, 208, 140, 0.17);
  &:hover { background: $green; color: #0c0d0f; }
  &.ask { background: $orange; color: #fff; }
  &:disabled { background: none; color: $dim; cursor: default; padding: 8px 4px; } }
.mk-row { display: flex; align-items: flex-start; gap: 10px; }
.mk-chip { flex: none; padding: 5px 11px; border-radius: 14px; font-size: 13.5px; font-weight: 600; background: rgba(255, 255, 255, 0.1); &.on { background: $orange; } }
.mk-want { margin: 14px 0 2px; font-size: 13.5px; font-weight: 600; color: $dim; }
.mk-order { display: flex; align-items: center; gap: 12px; padding: 9px 0; img { width: 60px; height: 30px; object-fit: contain; }
  &.done { opacity: 0.45; } & + & { border-top: 1px solid $rule; } }
.mk-dots { display: flex; gap: 5px;
  i { width: 11px; height: 11px; border-radius: 50%; box-sizing: border-box; border: 2px solid rgba(255, 255, 255, 0.35); &.on { background: $green; border-color: $green; } } }
.mk-note { margin: 10px 6px 14px; font-size: 14px; line-height: 1.42; color: $dim; }
</style>
