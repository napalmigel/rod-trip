<!-- The phone's Road app: where the road goes, the log, the car, what you have seen and read, and, small at its end, a way back and a way to start over. Nobody begins it here: life on
the road is the game (docs/trip/design.md §2), its switch is in the phone's Settings. Data: phone.trip.career (lua/ge/extensions/beamngFishing/trip/career.lua's view); what's pressed goes to
beamngFishing_core.uiTrip(what, arg). The looks it shares with the phone are said again here: Phone.vue's are scoped. -->
<template>
  <!-- not on it -->
  <div v-if="!c || !c.on" class="tr">
    <p class="tr-lead">An old car, a road, and somebody who drove it before you. You find what you need, you mend what you have.</p>
    <p class="tr-note">{{ c && c.why ? c.why + '.' : 'Life on the road is switched off.' }}<template v-if="c && c.saved"> Yours waits at {{ c.saved.km }} km, day {{ c.saved.days }}{{ c.saved.car ? ', with the ' + c.saved.car : '' }}.</template></p>
    <button class="tr-btn" @click="$emit('settings')">To the switch, in Settings</button>
  </div>

  <!-- on the road -->
  <div v-else class="tr on">
    <div v-if="c.goal" class="tr-card goal">
      <span class="tr-lab">Drive to</span>
      <b>{{ c.goal.name }}</b>
      <span>{{ c.goal.d }} {{ c.goal.road ? 'to drive from here' : 'from here, as the crow flies' }}</span>
      <button class="tr-btn" @click="$emit('do', 'gps')">Show me the road</button>
    </div>
    <div v-else-if="c.looking" class="tr-card goal">
      <span class="tr-lab">No road yet</span>
      <b>Drive a little</b>
      <span>The towns round here are still being asked. One of them will have you.</span>
    </div>
    <div v-else class="tr-card goal">
      <span class="tr-lab">The end of the road</span>
      <b>You are there</b>
      <button class="tr-btn main" @click="$emit('do', 'on')">There is another one behind it</button>
    </div>
    <p v-if="c.box" class="tr-box"><b>A lunchbox</b> with a stone on it, {{ c.box.d }} {{ c.box.dir }}</p>
    <ol class="tr-stops">
      <li v-for="(s, i) in arr(c.stops)" :key="i" :class="{ done: s.done, now: s.now }"><i></i><span>{{ s.name }}</span><small>{{ s.km }}</small></li>
    </ol>
    <div class="tr-stats"><span><b>{{ c.log.km }}</b>km</span><span><b>{{ c.log.days }}</b>{{ c.log.days === 1 ? 'day' : 'days' }}</span><span><b>{{ c.log.cars }}</b>{{ c.log.cars === 1 ? 'car' : 'cars' }}</span><span><b>{{ c.log.fish }}</b>fish</span></div>

    <div v-if="c.car" class="tr-card">
      <div class="tr-row"><b>{{ c.car.name }}</b><small>{{ c.car.d ? c.car.d + ' from here' : c.car.km.toLocaleString('en-US').replace(/,/g, ' ') + ' km' }}</small></div>
      <small v-if="c.car.habit" class="tr-habit">{{ c.car.habit }}</small>
      <div v-for="l in levels" :key="l[0]" class="tr-lv" :class="{ low: l[1] < 0.25 }"><span>{{ l[0] }}</span><i><u :style="{ width: Math.max(2, 100 * l[1]) + '%' }"></u></i></div>
    </div>

    <template v-if="arr(c.wanted).length || arr(c.orders).length">
      <div class="tr-lab out">Parts</div>
      <div class="tr-list">
        <div v-for="(o, i) in arr(c.orders)" :key="'o' + i" class="tr-li"><span class="tr-t">{{ o.name }}<small>{{ o.line }}</small></span><small>ordered</small></div>
        <div v-for="(w, i) in arr(c.wanted)" :key="'w' + i" class="tr-li"><span class="tr-t">{{ w.name }}<small v-if="w.car">For your {{ w.car }}</small></span><small>wanted</small></div>
      </div>
    </template>

    <template v-if="arr(c.wrecks).length">
      <div class="tr-lab out">Wrecks you have seen</div>
      <div class="tr-list">
        <button v-for="(w, i) in arr(c.wrecks)" :key="i" class="tr-li tap" @click="$emit('do', 'wreck', i + 1)"><span class="tr-t">{{ w.name }}<small>{{ w.how }}</small></span><small>{{ w.d }}</small></button>
      </div>
    </template>

    <template v-if="arr(c.cards).length">
      <div class="tr-lab out">Memory cards</div>
      <div v-for="k in arr(c.cards)" :key="'k' + k.n" class="tr-card mem">
        <div class="tr-row"><b>Unit {{ k.n }}</b><small>{{ k.open ? 'found' : k.d || '' }}</small></div>
        <span>{{ k.text }}</span>
        <button v-if="k.d && !k.open" class="tr-btn" @click="$emit('do', 'card', k.i)">Show me the way</button>
      </div>
    </template>

    <template v-if="arr(c.notes).length">
      <div class="tr-lab out">Words from No. 7</div>
      <div v-for="(n, i) in arr(c.notes)" :key="i" class="tr-paper">{{ n.text }}<small>{{ n.from }} · {{ n.where }}</small></div>
    </template>

    <div class="tr-foot">
      <button v-if="c.before" class="tr-link" @click="back">{{ asked === 'before' ? 'Sure? What came after is lost' : 'Something broke? Back to how it was ' + c.before.ago }}</button>
      <button class="tr-link" @click="over">{{ asked === 'over' ? 'Sure? This car, this road and the log are gone then' : 'Start over' }}</button>
      <small>Your own cars, money and tackle wait where you left them: Settings, Life on the road.</small>
    </div>
  </div>
</template>

<script setup>
import { ref, computed, onUnmounted } from "vue"

const props = defineProps({ trip: { type: Object, default: null } })
const emit = defineEmits(["do", "settings"])

const arr = v => (Array.isArray(v) ? v : [])           // (an empty Lua table arrives as {})
const c = computed(() => props.trip && props.trip.career)
const levels = computed(() => arr(c.value && c.value.car && c.value.car.levels).filter(l => typeof arr(l)[1] === "number"))

// what can't be taken back is asked for twice
const asked = ref(null)
let timer = null
function twice(id, go) {
  if (asked.value === id) { asked.value = null; go(); return }
  asked.value = id
  clearTimeout(timer)
  timer = setTimeout(() => { asked.value = null }, 4000)
}
const over = () => twice("over", () => emit("do", "over"))
const back = () => twice("before", () => emit("do", "before"))
onUnmounted(() => clearTimeout(timer))
</script>

<style scoped lang="scss">
$orange: var(--bng-orange-500);
$dim: rgba(235, 238, 245, 0.56);
$card: #1d1f23;
$rule: rgba(255, 255, 255, 0.08);
$head: Overpass, var(--fnt-defs);

button { font: inherit; color: inherit; border: 0; background: none; padding: 0; cursor: pointer; text-align: inherit; &:disabled { cursor: default; opacity: 0.45; } }
small { display: block; flex: none; font-size: 13.5px; line-height: 1.35; color: $dim; font-weight: 400; }
.tr-lead { margin: 0 6px 14px; font-size: 16.5px; line-height: 1.4; }
.tr-note { margin: 10px 6px 14px; font-size: 14px; line-height: 1.42; color: $dim; }
.tr-lab { font-size: 13.5px; font-weight: 600; color: $dim; &.out { margin: 20px 6px 8px; } }
.tr-card { display: flex; flex-direction: column; padding: 16px 18px; margin-bottom: 12px; border-radius: 22px; background: $card; font-size: 14.5px;
  > b { font: 800 27px/1.18 $head; }
  > small { margin-top: 8px; }
  &.goal { background: linear-gradient(135deg, #8a4a22, #3b2a24); .tr-lab, > span { color: rgba(255, 255, 255, 0.82); } }
  &.go { background: linear-gradient(135deg, #31475f, #1e2733); .tr-lab, > span { color: rgba(255, 255, 255, 0.82); } } }
.tr-btn { display: block; width: 100%; box-sizing: border-box; margin-top: 12px; padding: 12px; border-radius: 15px; text-align: center; font-weight: 600; background: rgba(255, 255, 255, 0.12);
  &:hover:not(:disabled) { background: rgba(255, 255, 255, 0.2); }
  &.main { background: $orange; &:hover:not(:disabled) { background: var(--bng-orange-b400); } } }
.tr-box { margin: 0 0 12px; padding: 12px 18px; border-radius: 18px; background: $card; font-size: 15px; b { color: #ffd08a; font-weight: 600; } }
.tr-foot { display: flex; flex-direction: column; margin: 26px 6px 6px; padding-top: 6px; border-top: 1px solid $rule; > small { margin-top: 14px; } }
.tr-link { margin-top: 12px; font-size: 14px; color: rgba(255, 255, 255, 0.75); text-align: center; &:hover { color: #fff; } }
.tr-list { border-radius: 20px; overflow: hidden; background: $card; margin-bottom: 12px; }
.tr-li { display: flex; align-items: center; gap: 12px; width: 100%; box-sizing: border-box; min-height: 34px; padding: 11px 16px;
  & + & { border-top: 1px solid $rule; }
  &:hover:not(:disabled) { background: #26292e; }
  &.end .tr-t { color: #ff8d7a; } }
.tr-t { flex: 1; min-width: 0; font-weight: 600; line-height: 1.28; }
.tr-go { width: 9px; height: 15px; path { fill: none; stroke: $dim; stroke-width: 2.6; stroke-linecap: round; stroke-linejoin: round; } }

/* the road: a line with its stops */
.tr-stops { list-style: none; margin: 4px 8px 14px; padding: 0;
  li { position: relative; display: flex; align-items: baseline; gap: 12px; padding: 5px 0 5px 24px; font-size: 15.5px; color: $dim;
    &::before { content: ""; position: absolute; left: 6px; top: 0; bottom: 0; width: 3px; background: rgba(255, 255, 255, 0.16); }
    &:first-child::before { top: 14px; } &:last-child::before { bottom: calc(100% - 16px); }
    i { position: absolute; left: 1px; top: 10px; width: 13px; height: 13px; box-sizing: border-box; border-radius: 50%; background: #0c0d0f; border: 3px solid rgba(255, 255, 255, 0.35); }
    span { flex: 1; }
    &.done { i { background: #6fd08c; border-color: #6fd08c; } &::before { background: #6fd08c; } }
    &.now { color: #fff; font-weight: 600; i { border-color: var(--bng-orange-500); } } } }
.tr-stats { display: grid; grid-template-columns: repeat(4, 1fr); padding: 14px 0; margin-bottom: 12px; border-radius: 20px; background: $card; text-align: center; font-size: 13.5px; color: $dim;
  b { display: block; font: 800 24px/1.2 $head; color: #fff; } }
.tr-row { display: flex; align-items: baseline; justify-content: space-between; gap: 10px; margin-bottom: 8px; b { font-size: 18px; font-weight: 600; } small { flex: none; } }
.tr-card.mem { font: 400 14px/1.45 "Roboto Mono", Consolas, monospace; background: #14201b; color: #a9d8b8; .tr-row b { font: 600 15px/1.2 var(--fnt-defs); color: #d8f0de; } }
.tr-habit { margin: -6px 0 8px; font-style: italic; }
.tr-lv { display: flex; align-items: center; gap: 12px; padding: 4px 0; font-size: 14.5px;
  span { width: 72px; color: $dim; }
  i { flex: 1; height: 6px; border-radius: 3px; overflow: hidden; background: rgba(255, 255, 255, 0.1); }
  u { display: block; height: 100%; border-radius: 3px; background: rgba(255, 255, 255, 0.62); }
  &.low { span { color: #fff; } u { background: #e5533d; } } }
.tr-paper { margin: 0 4px 10px; padding: 14px 16px 12px; border-radius: 3px; background: #d8cbae; color: #2b2620; font-size: 15.5px; line-height: 1.42; box-shadow: 0 3px 8px rgba(0, 0, 0, 0.4);
  small { margin-top: 8px; color: rgba(43, 38, 32, 0.66); } &:nth-child(odd) { transform: rotate(-0.6deg); } &:nth-child(even) { transform: rotate(0.5deg); } }
</style>
