<!-- The phone's Help app: the way out of everything (docs/trip/design.md, 'Stranded'): what's wrong, a lift (you alone), a tow (you and the car), each with where to, how long and what it costs, asked
twice; under it the cars you left behind and the loan. It must always be there and always work, so it asks for nothing else. Data: phone.trip.career's help, left, loan (career.lua's view); what's
pressed goes to beamngFishing_core.uiTrip(what, arg). -->
<template>
  <div class="hp">
    <div class="hp-top" :class="{ bad: h.why }">
      <b>{{ h.why || 'No problems' }}</b>
      <span>{{ h.why ? 'Call a lift or a tow.' : 'If you get stranded, call a lift or a tow here.' }}</span>
    </div>

    <!-- stuck, and maybe not by your driving: for nothing, always there -->
    <div v-if="free && (free.you || free.car)" class="hp-card" :class="{ now: free.why || free.before }">
      <div class="hp-row"><b>Stuck?</b><small>Free</small></div>
      <p>{{ free.why ? free.why + '. ' : '' }}Moves you or the car back to the last safe place. Damage stays.</p>
      <button v-if="free.before" class="hp-btn" :class="{ ask: asked === 'free:before' }" @click="call('free:before')">{{ asked === 'free:before' ? 'Sure? Press again' : 'Map glitch: restore car' }}</button>
      <button v-if="free.you" class="hp-btn" :class="{ ask: asked === 'free:you' }" @click="call('free:you')">{{ asked === 'free:you' ? 'Sure? Press again' : 'Recover me' }}</button>
      <button v-if="free.car" class="hp-btn" :class="{ ask: asked === 'free:car' }" @click="call('free:car')">{{ asked === 'free:car' ? 'Sure? Press again' : 'Recover ' + free.car }}</button>
    </div>
    <div v-if="h.lift" class="hp-card">
      <div class="hp-row"><b>Lift</b><small>{{ hours(h.lift.hours) }}</small></div>
      <p>To {{ h.lift.to }}{{ h.lift.d ? ', ' + h.lift.d : '' }}. Only you and your backpack. The car stays where it is, with everything in it.</p>
      <button class="hp-btn" :class="{ ask: asked === 'lift' }" @click="call('lift')">{{ asked === 'lift' ? 'Sure? Press again' : 'Call a lift' }}</button>
      <small>{{ h.lift.text }}</small>
    </div>
    <div v-if="h.tow" class="hp-card">
      <div class="hp-row"><b>Tow</b><small>${{ h.tow.price }}</small></div>
      <p>To {{ h.tow.to }}{{ h.tow.d ? ', ' + h.tow.d : '' }}. You and {{ h.tow.car }}. Damage stays.</p>
      <button class="hp-btn" :class="{ ask: asked === 'tow' }" @click="call('tow')">{{ asked === 'tow' ? 'Sure? Press again' : 'Call a tow truck' }}</button>
      <small v-if="h.tow.wait">Not enough money: takes what you have, arrives in {{ h.tow.wait }} hours</small>
    </div>
    <p v-if="!h.lift && !h.tow" class="hp-note">No lift or tow available here. Walk to a road, then try again.</p>

    <template v-if="left.length">
      <div class="hp-lab">Cars left behind</div>
      <div v-for="k in left" :key="k.id" class="hp-card car">
        <div class="hp-row"><b>{{ k.name }}</b><small>{{ k.d }}</small></div>
        <p>{{ k.text }}<template v-if="k.gone"> · some taken</template></p>
        <button class="hp-btn" @click="$emit('do', 'car', k.id)">Set route</button>
      </div>
    </template>
    <p v-if="loan" class="hp-note">Loaner: return it to {{ loan.name }}{{ loan.d ? ', ' + loan.d : '' }}{{ loan.deposit ? ', and get your $' + loan.deposit + ' deposit back' : '' }}.</p>
  </div>
</template>

<script setup>
import { ref, computed, onUnmounted } from "vue"

const props = defineProps({ trip: { type: Object, default: null } })
const emit = defineEmits(["do"])

const c = computed(() => (props.trip && props.trip.career) || {})
const h = computed(() => c.value.help || {})
const free = computed(() => h.value.free)
const left = computed(() => (Array.isArray(c.value.left) ? c.value.left : []))      // (an empty Lua table arrives as {})
const loan = computed(() => c.value.loan)
const hours = n => (n ? (n === 1 ? "1 hour" : n + " hours") : "")

// what can't be taken back is asked for twice
const asked = ref(null)
let timer = null
function call(what) {
  clearTimeout(timer)
  if (asked.value === what) { asked.value = null; emit("do", ...what.split(":")); return }
  asked.value = what
  timer = setTimeout(() => { asked.value = null }, 4000)
}
onUnmounted(() => clearTimeout(timer))
</script>

<style scoped lang="scss">
$orange: var(--bng-orange-500);
$dim: rgba(235, 238, 245, 0.62);
$head: Overpass, var(--fnt-defs);

button { font: inherit; color: inherit; border: 0; padding: 0; cursor: pointer; }
small { font-size: 13.5px; line-height: 1.35; color: $dim; }
.hp-top { display: flex; flex-direction: column; gap: 6px; padding: 18px; margin-bottom: 12px; border-radius: 22px; background: #1d1f23; font-size: 15px; line-height: 1.35;
  b { font: 800 25px/1.18 $head; } span { color: $dim; }
  &.bad { background: linear-gradient(135deg, #a5372b, #4b211d); span { color: rgba(255, 255, 255, 0.85); } } }
.hp-card { padding: 16px 18px; margin-bottom: 12px; border-radius: 22px; background: #1d1f23; font-size: 15px;
  p { margin: 0; line-height: 1.42; color: rgba(255, 255, 255, 0.86); }
  > small { display: block; margin-top: 10px; }
  &.now { background: linear-gradient(135deg, #7a4a1d, #33241a); }
  &.car { background: linear-gradient(135deg, #31475f, #1e2733); } }
.hp-row { display: flex; align-items: baseline; justify-content: space-between; gap: 10px; margin-bottom: 6px; b { font-size: 19px; font-weight: 600; } small { flex: none; } }
.hp-btn { display: block; width: 100%; box-sizing: border-box; margin-top: 12px; padding: 13px; border-radius: 15px; text-align: center; font-weight: 600; background: rgba(255, 255, 255, 0.12);
  &:hover { background: rgba(255, 255, 255, 0.2); } &.ask { background: $orange; } }
.hp-lab { margin: 20px 6px 8px; font-size: 13.5px; font-weight: 600; color: $dim; }
.hp-note { margin: 10px 6px 14px; font-size: 14px; line-height: 1.42; color: $dim; }
</style>
