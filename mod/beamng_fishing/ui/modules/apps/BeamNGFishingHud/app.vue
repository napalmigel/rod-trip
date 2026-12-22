<!-- The fishing HUD: the hotbar (rods, baits, the cooler) with the money and the keys, above it what the rod is doing:
the swing's power, the float, the bite, the fight's tension and line, the catch just landed, a goal reached, the
boat's sounder; and, at the screen's
centre, the crosshair with the item looked at or carried and what the keys do with it. The game's own look, from its own
parts: the crosshair and its card are the vehicle triggers' (VehicleTriggerCrosshair.vue), the catch and the goals its
toasts (ToastItem.vue), the keys its BngBinding (whatever they're bound to), the colours its --bng-* ones.
Data: 'BeamNGFishingHud' from lua/ge/extensions/beamngFishing/core.lua. -->
<template>
  <div class="fh" v-if="s && s.walking && !s.menuOpen">
    <!-- (the app's box is the bottom strip and clips what is outside it: the crosshair goes over the whole screen) -->
    <Teleport to="body">
      <div class="bf-aim" v-if="aimShown">
        <div class="dot" :class="{ on: !!target }"></div>
        <!-- the item, under the crosshair: its name, grade and weight; then a row a key, the lesser ones dimmer -->
        <div class="aim-pill" v-if="target">
          <div class="aim-head">
            <span class="aim-name">{{ target.name }}</span>
            <span v-if="target.grade" class="grade" :class="'g-' + target.grade.toLowerCase()">{{ target.grade }}</span>
            <span class="aim-sub" v-if="target.detail">{{ target.detail }}</span>
          </div>
          <div v-for="(k, i) in keys" :key="i" class="aim-row" :class="{ extra: k.extra, tip: !k.key }">
            <span v-if="k.key" class="aim-key"><BngBinding :action="k.act || ACTIONS[k.key]" show-unassigned /></span>{{ k.text }}
          </div>
        </div>
      </div>
      <!-- the fight's dial, bottom right (like a car's speedometer; Call of the Wild: The Angler and Fishing Planet put
           their tension dial there): the line's tension on the outer arc and the needle, the fish's stamina on the inner
           ring, the distance in the middle, the call in the gap at the bottom. The swing and the bite use it too. -->
      <div class="bf-dial" v-if="dial">
        <svg viewBox="0 0 200 200" class="dial-svg">
          <circle cx="100" cy="100" r="97" class="d-plate" />
          <path :d="arc(84, 0, 1)" class="d-track" />
          <template v-if="dial.zones">
            <path :d="arc(84, 0.7, 0.85)" class="d-zone warn" />
            <path :d="arc(84, 0.85, 1)" class="d-zone hot" />
          </template>
          <line v-for="t in TICKS" :key="t" v-bind="tick(t)" class="d-tick" :class="{ major: t % 0.25 < 1e-6 }" />
          <path v-if="dial.value > 0.002" :d="arc(84, 0, dial.value)" class="d-fill" :class="dial.tone" />
          <!-- the drag: a mark across the tension arc (let go, the spool gives line past it), red when set so tight a
               lunge can break the line, flashing while line runs off -->
          <line v-if="dial.drag != null" v-bind="mark(dial.drag)" class="d-drag"
            :class="{ tight: dial.dragTight, slip: dial.slip }" />
          <template v-if="dial.inner !== null">
            <path :d="arc(70, 0, 1)" class="d-track thin" />
            <path v-if="dial.inner > 0.002" :d="arc(70, 0, dial.inner)" class="d-fill thin stamina" />
          </template>
          <g v-if="dial.needle" class="d-needle" :style="{ transform: 'rotate(' + (150 + 240 * dial.value - 270) + 'deg)' }">
            <line x1="100" y1="38" x2="100" y2="10" />
          </g>
        </svg>
        <div class="dial-mid">
          <div class="dial-big">{{ dial.big }}<small v-if="dial.unit">{{ dial.unit }}</small></div>
          <div class="dial-small" :class="{ hot: dial.smallHot }">{{ dial.small }}</div>
        </div>
        <div class="dial-call" :class="dial.callTone"><BngBinding v-if="dial.mouse" action="beamngFishing_use" />{{ dial.call }}</div>
        <!-- the rod's angle while the fish runs off to a side: which way to turn the rod (against its run), lit once
             the rod is there (side strain: Call of the Wild: The Angler shows its rod direction this way) -->
        <div v-if="dial.turn" class="dial-turn" :class="[dial.turn, { on: dial.lever }]">
          <svg viewBox="0 0 12 20"><path :d="dial.turn === 'left' ? 'M10 2 L2 10 L10 18' : 'M2 2 L10 10 L2 18'" /></svg>
        </div>
      </div>
    </Teleport>

    <div class="stage" v-if="s.phase !== 'off'">
      <!-- the catch -->
      <div v-if="s.phase === 'landing' && s.catch" class="toast" :class="'a-' + (s.catch.gold ? 'gold' : s.catch.tier)">
        <img :src="icon('fish_' + s.catch.id + (s.catch.gold ? '_gold' : ''))" />
        <div class="toast-body">
          <span class="tag">{{ tierName(s.catch) }}</span>
          <div class="toast-name">{{ s.catch.junk ? 'Just a ' + s.catch.name.toLowerCase() : s.catch.name }}</div>
          <div class="toast-sub">
            {{ s.catch.weight }}
            <span v-if="s.catch.new" class="good"> · new species</span>
            <span v-else-if="s.catch.best" class="good"> · personal best</span>
            <span v-if="s.catch.trophy" class="good"> · trophy</span>
          </div>
        </div>
        <div class="toast-price">${{ s.catch.value }}</div>
      </div>

      <!-- the rest: a line of text -->
      <div v-else-if="statusText" class="status" :class="{ warn: s.phase === 'result' || s.aim === false }">
        {{ statusText }}
        <span v-if="s.water && (s.phase === 'waiting' || s.phase === 'nibble')" class="dim">
          · {{ cap(s.water.kind) }}, {{ s.water.depth }} m<template v-if="driftText"> · {{ driftText }}</template><template
            v-if="s.light"> · lit by {{ lightText }}</template>
        </span>
      </div>
    </div>
    <!-- a goal reached: what it was and what it paid -->
    <div v-if="s.goal" class="toast goal"><BngIcon :type="icons.medal" /><div class="toast-body"><span class="tag">{{ s.goal.tag || 'Goal reached' }}</span>
      <div class="toast-name">{{ s.goal.title }}</div></div><div v-if="s.goal.pay" class="toast-price">+${{ s.goal.pay }}</div></div>
    <div v-if="s.banner" class="banner">{{ s.banner }}</div>

    <!-- a contest being fished: the time left, your place and score, the leader's -->
    <div v-if="s.contest" class="helm">
      <span class="dim">{{ s.contest.title }}</span><b>{{ s.contest.left }}</b>
      <span class="sep" /><b>{{ s.contest.place }}</b><span class="dim">&nbsp;of {{ s.contest.of }}</span>
      <span class="sep" /><span class="dim">You</span><b>{{ s.contest.mine }}</b>
      <template v-if="s.contest.lead"><span class="sep" /><span class="dim">Lead</span><b>{{ s.contest.lead }}</b></template>
    </div>

    <!-- in the boat: its sounder (the depth, how good the water under it is), its speed, the anchor -->
    <div v-if="s.boat" class="helm">
      <span class="dim">Depth</span><b>{{ s.boat.depth != null ? s.boat.depth + ' m' : 'aground' }}</b>
      <span class="sep" /><span class="dim">Fish</span>
      <span class="echo"><i v-for="k in 5" :key="k" :class="{ on: (s.boat.fish || 0) * 5 >= k - 0.5 }"></i></span>
      <span class="sep" /><b>{{ Math.round((s.boat.speed || 0) * 3.6) }}</b><span class="dim">&nbsp;km/h</span>
      <template v-if="s.boat.anchor"><span class="sep" /><span class="amber">Anchor down</span></template>
    </div>

    <div class="bar">
      <div class="money">${{ s.money }}</div>
      <div class="slots">
        <div v-for="(it, k) in s.slots" :key="k" class="slot" :class="[slotClass(it), { open: s.carrying && it.empty }]">
          <template v-if="!it.empty">
            <img v-if="it.id !== 'none'" :src="icon(it.icon || (it.kind === 'rod' ? 'rod_' : 'bait_') + it.id)" />
            <span v-else class="bare">∅</span>
            <b v-if="it.kind !== 'rod' && it.count >= 0 && !it.durable">{{ it.count }}</b>
          </template>
          <i>{{ k + 1 }}</i>
        </div>
      </div>
      <div class="cooler" :class="{ full: s.cooler >= s.capacity }">
        <img :src="icon('cooler')" /><span>{{ s.cooler }}<span class="dim">/{{ s.capacity }} kg</span></span>
      </div>
    </div>
    <div class="under">
      <template v-if="s.rest">
        <span class="dim">{{ s.rest.rod }} in its rest<template v-if="s.rest.dist != null"> · {{ s.rest.dist }} m</template></span>
        <span class="key"><BngBinding action="beamngFishing_grab" />take the rod<template v-if="s.rest.bell === 'ringing'"> - strike!</template></span>
      </template>
      <template v-else>
        <span v-if="s.phase !== 'off' && !s.hanging" class="dim">{{ s.rodName }} · {{ s.baitName }}</span>
        <span v-for="(k, i) in lineKeys" :key="i" class="key"><BngBinding :action="k.a" show-unassigned />{{ k.t }}</span>
      </template>
    </div>
  </div>
</template>

<script setup>
import { ref, computed, onMounted, onUnmounted } from "vue"
import { useEvents } from "@/services/events"
import { BngBinding, BngIcon, icons } from "@/common/components/base"

const ICONS = "/ui/modules/apps/BeamNGFishingHud/icons/"
const TIERS = { common: "Common", uncommon: "Uncommon", rare: "Rare", legendary: "Legendary", junk: "Junk" }
const events = useEvents()
const s = ref(null)

function lua(cmd) {
  if (window.bngApi && window.bngApi.engineLua) window.bngApi.engineLua(`if beamngFishing_core then ${cmd} end`)
}
const icon = name => ICONS + name + ".png"
const cap = t => (t ? t.charAt(0).toUpperCase() + t.slice(1) : "")
const tierName = c => (c.gold ? "Golden" : TIERS[c.tier] || "")
// a slot: empty (nothing, or what you don't have now), the rod in hand (a light frame), the bait on the hook (an amber line)
function slotClass(it) {
  if (it.empty) return "empty"
  return it.active ? (it.kind === "rod" ? "held" : "hooked") : ""
}

// the crosshair: while the mouse turns the view, the rod away or in hand but not mid-cast
const aimShown = computed(() => {
  const v = s.value
  return !!v && v.mouseLook && (v.phase === "off" || v.phase === "ready" || !!v.carrying || !!v.look)
})
const target = computed(() => (s.value && (s.value.carrying || s.value.look) ? s.value.target || null : null))
// (an empty Lua table arrives as {}: only a real list is one)
const list = v => (Array.isArray(v) ? v : [])
const keys = computed(() => {
  const all = list(s.value && s.value.itemKeys)
  return [...all.filter(k => !k.extra), ...all.filter(k => k.extra)]
})
// the actions behind the keys core.lua names (k.act: another one)
const F = "beamngFishing_"
const ACTIONS = { LMB: F + "grab", RMB: F + "throw", MW: F + "reach", E: F + "take", R: F + "rotate", F: "toggleWalkingMode" }
// the key line under the hotbar
const lineKeys = computed(() => {
  const v = s.value
  if (!v) return []
  const menus = [{ a: F + "menu", t: "backpack" }, { a: F + "phone", t: "phone" }]
  if (v.phase === "off") {
    return v.boat ? [{ a: F + "toggleRod", t: "rod" }, { a: "parkingbrake_toggle", t: "anchor" }, { a: F + "boatOut", t: "step out" }, ...menus]
      : [{ a: F + "toggleRod", t: "rod" }, ...menus]
  }
  if (v.hanging) return [{ a: F + "grab", t: "hold: take it off the hook" }, { a: F + "cancel", t: "let it go" }]
  const out = [{ a: F + "use", t: actionText.value }]
  if (v.phase === "hooked") {
    if (v.drag != null) out.push({ a: F + "wheel", t: `drag ${Math.round(v.drag * 100)} %` })
    return out
  }
  if (v.phase === "ready") return [...out, { a: F + "wheel", t: "bait" }, { a: F + "toggleRod", t: "put away" }]
  return [...out, { a: F + "cancel", t: "reel in" }]
})

const statusText = computed(() => {
  const v = s.value
  if (!v) return ""
  switch (v.phase) {
    case "ready": return v.aim === false ? "No water ahead" : ""
    case "flying": return ""
    case "waiting":
      if (v.rest) return "In its rest: listen for the bell"
      if (v.trolling) return "Trolling: keep it slow"
      if (v.tackle === "lure") return v.retrieving ? "Working the lure" : v.stopGo > 0 ? "Pause..." : "The lure sinks: wind it in"
      if (v.tackle === "sinker") return "On the bottom: watch the rod tip"
      return "Waiting for a bite"
    case "nibble":
      if (v.rest) return "The bell tinged"
      return v.tackle === "sinker" ? "A knock on the tip" : "Something's nibbling"
    case "result": return v.result || ""
    default: return ""
  }
})
// the left mouse's word in the key line: a lure is worked, a float or a lead wound in
const actionText = computed(() => {
  const v = s.value
  if (!v) return ""
  if (v.phase === "hooked") return "reel"
  if (v.phase === "waiting" || v.phase === "nibble") return v.tackle === "lure" ? "work the lure" : "wind in"
  return "cast"
})
// a float on a river: carried by the current, or why it stopped; the light on the water at night
const HELD = { line: "on a tight line", bank: "caught at the bank", far: "drifted as far as it goes" }
const driftText = computed(() => {
  const d = s.value && s.value.drift
  if (!d) return ""
  return d.on ? `drifting ${d.speed} m/s` : HELD[d.held] || ""
})
const lightText = computed(() => {
  const by = s.value && s.value.light && s.value.light.by
  return by === "lanterns" ? "your lantern" : by || "a light"
})
// the dial: a fraction (0 .. 1) along its 240-degree sweep (from the lower left, over the top, to the lower right) as
// an arc of radius r; and its ticks
const TICKS = [0, 0.1, 0.2, 0.25, 0.3, 0.4, 0.5, 0.6, 0.7, 0.75, 0.8, 0.9, 1]
const polar = (r, t) => {
  const a = ((150 + 240 * t) * Math.PI) / 180
  return [100 + r * Math.cos(a), 100 + r * Math.sin(a)]
}
function arc(r, t0, t1) {
  const [x0, y0] = polar(r, t0)
  const [x1, y1] = polar(r, t1)
  const large = (t1 - t0) * 240 > 180 ? 1 : 0
  return `M ${x0.toFixed(2)} ${y0.toFixed(2)} A ${r} ${r} 0 ${large} 1 ${x1.toFixed(2)} ${y1.toFixed(2)}`
}
function tick(t) {
  const major = t % 0.25 < 1e-6
  const [x1, y1] = polar(major ? 92 : 93, t)
  const [x2, y2] = polar(97, t)
  return { x1, y1, x2, y2 }
}
// (a mark straight across the tension arc at t)
function mark(t) {
  const [x1, y1] = polar(76, t)
  const [x2, y2] = polar(92, t)
  return { x1, y1, x2, y2 }
}
const dial = computed(() => {
  const v = s.value
  if (!v) return null
  if (v.phase === "hooked") {
    const t = Math.min(1, v.tension || 0)
    const near = v.lineMax && v.dist > v.lineMax * 0.85                 // (the spool nearly empty)
    // (a run off to one side: the rod turned the other way; runSide -1 left, 1 right)
    const turn = !v.junk && v.runSide ? (v.runSide > 0 ? "left" : "right") : null
    return {
      value: t, needle: true, zones: true, tone: t > 0.85 ? "hot" : t > 0.7 ? "warn" : "",
      inner: v.junk ? null : Math.max(0, v.stamina || 0),
      big: Math.round(v.dist || 0), unit: " m", small: `of ${v.lineMax} m` + (v.junk ? " · heavy" : ` · ${staminaText.value.toLowerCase()}`),
      smallHot: near, call: callText.value, callTone: callClass.value,
      drag: v.drag != null ? Math.min(1, v.drag) : null, dragTight: !!v.dragTight, slip: !!v.dragSlip,
      turn, lever: !!v.against && (v.angle || 0) >= 0.8,
    }
  }
  if (v.phase === "charging") {
    return { value: v.power || 0, needle: true, zones: false, tone: "amber", inner: null,
      big: Math.round((v.power || 0) * 100), unit: "%", small: "let go to cast", call: "Power", callTone: "" }
  }
  if (v.phase === "bite") {
    return { value: v.window || 0, needle: false, zones: false, tone: "amber", inner: null,
      big: "Bite", unit: "", small: v.rest ? "look at the rod" : "", call: "Strike", callTone: "run", mouse: true }
  }
  return null
})

const callText = computed(() => {
  const v = s.value
  if (!v) return ""
  if (v.tension > 0.85) return "Ease off"
  if (v.running) return "Let it run"
  return v.reeling ? "Reeling" : "Reel in"
})
const callClass = computed(() => {
  const v = s.value
  if (!v) return ""
  if (v.tension > 0.85) return "hot"
  return v.running ? "run" : ""
})
const staminaText = computed(() => {
  const x = s.value ? s.value.stamina : 1
  if (x > 0.66) return "Full of fight"
  if (x > 0.25) return "Tiring"
  return "Worn out"
})

function onHud(data) { s.value = data }
onMounted(() => {
  events.on("BeamNGFishingHud", onHud)
  lua("beamngFishing_core.hudMounted(true)")
})
onUnmounted(() => {
  if (events.off) events.off("BeamNGFishingHud", onHud)
  lua("beamngFishing_core.hudMounted(false)")
})
</script>

<style scoped lang="scss">
$text: var(--bng-off-white);
$muted: rgba(var(--bng-off-white-rgb), 0.62);
$panel: rgba(var(--bng-off-black-rgb), 0.72);        /* every plate: dark enough to read over sky, sand or water */
$accent: var(--bng-orange-b400);
$red: var(--bng-add-red-500);
$green: var(--bng-add-green-400);
$head: Overpass, var(--fnt-defs);

.fh {
  position: absolute; inset: 0; display: flex; flex-direction: column; justify-content: flex-end; align-items: center;
  font-family: var(--fnt-defs); font-size: 1rem; color: $text; pointer-events: none; padding-bottom: 0.4rem;
}
/* a plate: the dark backing every piece of the HUD sits on */
%plate { background: $panel; border-radius: var(--bng-corners-2); }
.dim { color: $muted; }
.stage { flex: 1; width: 100%; display: flex; flex-direction: column; align-items: center; justify-content: flex-end; gap: 0.5rem; padding-bottom: 0.6rem; }

/* the crosshair and its card, as the vehicle triggers' (teleported to the page: over the whole screen) */
.bf-aim { position: fixed; inset: 0; pointer-events: none; z-index: 1; font-family: var(--fnt-defs); color: $text; }
.dot {
  position: absolute; left: 50%; top: 50%; width: 0.375rem; height: 0.375rem; transform: translate(-50%, -50%); border-radius: 50%;
  background: var(--bng-off-white); filter: drop-shadow(0 0 2px var(--bng-black-o8));
  &.on { box-shadow: 0 0 0 2px var(--bng-off-white); }
}
.aim-pill {
  position: absolute; left: 50%; top: 50%; transform: translate(-50%, 2.5rem); padding: 0.1rem 0.25rem 0.15rem 0.1rem; white-space: nowrap;
  background: var(--bng-cool-gray-800); border-radius: var(--bng-corners-2); filter: drop-shadow(0 0 2px var(--bng-black-o8));
}
.aim-head { display: flex; align-items: center; gap: 0.5rem; padding: 0.25rem 0.5rem 0.2rem; }
.aim-name { font-weight: 700; }
.aim-sub { font-size: 0.85rem; color: $muted; }
.aim-row { display: flex; align-items: center; gap: 0.35rem; padding: 0.1rem 0.4rem 0.1rem 0.1rem;
  &.extra { font-size: 0.85rem; color: $muted; } &.tip { padding: 0.1rem 0.5rem 0.2rem; } }
.aim-key { min-width: 2rem; box-sizing: border-box; text-align: center; padding-right: 0.25rem; border-right: 1px solid rgba(var(--bng-off-white-rgb), 0.2); }
.grade {
  font-size: 0.75rem; font-weight: 700; padding: 0 0.4rem; border-radius: var(--bng-corners-1); color: var(--bng-off-black); background: var(--bng-cool-gray-200);
  &.g-alive, &.g-fresh { background: $green; } &.g-good { background: var(--bng-ter-yellow-200); }
  &.g-stale { background: $accent; } &.g-spoiled { background: $red; color: #fff; }
}

/* the fight's dial, bottom right (teleported: over the whole screen) */
.bf-dial {
  position: fixed; right: 2.5rem; bottom: 2.5rem; width: 15rem; height: 15rem; pointer-events: none; z-index: 1;
  font-family: var(--fnt-defs); color: $text; animation: fade 0.15s ease-out;
}
.dial-svg { position: absolute; inset: 0; width: 100%; height: 100%; overflow: visible; }
.d-plate { fill: $panel; }
.d-track { fill: none; stroke: rgba(var(--bng-off-white-rgb), 0.14); stroke-width: 10;
  &.thin { stroke-width: 4; } }
.d-zone { fill: none; stroke-width: 10; &.warn { stroke: rgba(var(--bng-orange-b400-rgb), 0.35); } &.hot { stroke: rgba(var(--bng-add-red-500-rgb), 0.55); } }
.d-tick { stroke: rgba(var(--bng-off-white-rgb), 0.35); stroke-width: 1.2; &.major { stroke: rgba(var(--bng-off-white-rgb), 0.7); stroke-width: 2; } }
.d-fill { fill: none; stroke: $text; stroke-width: 10;
  &.warn, &.amber { stroke: $accent; } &.hot { stroke: $red; }
  &.thin { stroke-width: 4; } &.stamina { stroke: var(--bng-add-blue-400); } }
.d-needle { transform-origin: 100px 100px; transition: transform 0.08s linear;
  line { stroke: #fff; stroke-width: 3.5; filter: drop-shadow(0 0 2px rgba(0, 0, 0, 0.8)); } }
.dial-mid { position: absolute; left: 0; right: 0; top: 50%; transform: translateY(-10%); text-align: center; }
.dial-big { font: 800 italic 2.6rem/1 $head; color: #fff;
  small { font-size: 1rem; color: $muted; margin-left: 1px; } }
.dial-small { font-size: 0.8rem; color: $muted; margin-top: 0.2rem; &.hot { color: $red; } }
.dial-call {
  position: absolute; left: 50%; bottom: 0.9rem; transform: translateX(-50%); white-space: nowrap; display: flex; gap: 0.35rem;
  align-items: center; font: 800 italic 1.15rem/1 $head; color: #fff;
  &.run { color: $accent; } &.hot { color: $red; }
}
.d-drag { stroke: $accent; stroke-width: 3; filter: drop-shadow(0 0 1.5px rgba(0, 0, 0, 0.9));
  &.tight { stroke: $red; } &.slip { animation: blink 0.25s steps(2) infinite; } }
/* the way to turn the rod: a chevron off the dial's side, dim until the rod is there */
.dial-turn { position: absolute; top: 50%; width: 1.4rem; height: 2.25rem; margin-top: -1.1rem;
  &.left { left: -1.9rem; } &.right { right: -1.9rem; }
  svg { width: 100%; height: 100%; overflow: visible; }
  path { fill: none; stroke: rgba(var(--bng-off-white-rgb), 0.75); stroke-width: 3; stroke-linecap: square;
    filter: drop-shadow(0 1px 2px rgba(0, 0, 0, 0.8)); animation: blink 0.8s ease-in-out infinite alternate; }
  &.on path { stroke: $accent; animation: none; } }

.status { @extend %plate; padding: 0.35rem 0.9rem; &.warn { color: $accent; } }
.helm { @extend %plate; display: flex; align-items: center; font-size: 0.95rem; padding: 0.3rem 0.9rem; margin-bottom: 0.4rem;
  b { font: 800 italic 1.1rem/1.2 $head; margin-left: 0.4rem; } .sep { display: inline-block; width: 1.1rem; } .amber { color: $accent; font-weight: 700; } }
/* (the sounder's five bars: how many are lit is how good the water under the boat is) */
.echo { display: inline-flex; align-items: flex-end; gap: 2px; height: 0.85rem; margin-left: 0.4rem;
  i { width: 0.25rem; background: rgba(var(--bng-off-white-rgb), 0.18);
    @for $n from 1 through 5 { &:nth-child(#{$n}) { height: 20% * $n; } }
    &.on { background: $green; } } }
.banner { @extend %plate; font-size: 0.95rem; padding: 0.3rem 0.8rem; margin-bottom: 0.5rem; }

/* the catch, a goal reached: the game's toast, its accent the catch's tier */
.toast {
  --accent: var(--bng-cool-gray-300);
  display: flex; align-items: center; gap: 0.9rem; min-width: 24rem; padding: 0.55rem 1.2rem 0.55rem 1.1rem; border-radius: var(--bng-corners-2);
  background: linear-gradient(90deg, var(--accent) 0 0.375rem, color-mix(in srgb, var(--accent) 40%, transparent) 0.375rem, transparent 60%), var(--bng-cool-gray-800);
  box-shadow: 0 0.75rem 2rem rgb(0 0 0 / 45%); animation: fade 0.2s ease-out;
  img { width: 7rem; height: 3.5rem; filter: drop-shadow(0 3px 4px rgba(0, 0, 0, 0.35)); }
}
.toast.goal { --accent: #{$accent}; margin-bottom: 0.5rem; font-size: 1.9rem; padding-left: 1.2rem; .toast-body, .toast-price { font-size: 1rem; } }
.toast-body { flex: 1; }
.tag { font-size: 0.85rem; font-weight: 600; }
.toast-name { font: 800 italic 1.35rem/1.15 $head; }
.toast-sub { font-size: 0.85rem; color: $muted; .good { color: $green; font-weight: 600; } }
.toast .toast-price { font: 800 italic 1.5rem/1 $head; color: $green; }
.a-uncommon { --accent: var(--bng-add-green-500); } .a-rare { --accent: var(--bng-add-blue-500); }
.a-legendary { --accent: var(--bng-add-magenta-500); } .a-gold { --accent: var(--bng-ter-yellow-400); } .a-junk { --accent: var(--bng-ter-peach-500); }

/* the hotbar: the money, the slots and the cooler on one plate (no backdrop-filter: blurring the game costs frames) */
.bar { @extend %plate; display: flex; align-items: center; gap: 0.75rem; padding: 0.25rem 0.8rem; }
.money { font: 800 italic 1.25rem/1 $head; min-width: 4rem; text-align: right; color: $green; }
.slots { display: flex; gap: 0.25rem; }
.slot {
  position: relative; width: 3.2rem; height: 3.2rem; border-radius: var(--bng-corners-1); background: rgba(var(--bng-cool-gray-600-rgb), 0.45);
  display: flex; align-items: center; justify-content: center; overflow: hidden;
  &.empty { background: rgba(var(--bng-cool-gray-600-rgb), 0.15); }
  &.open { box-shadow: inset 0 0 0 0.1rem rgba(var(--bng-off-white-rgb), 0.45); }   /* (hands full: it can go in here) */
  &.held { background: var(--bng-cool-gray-600); box-shadow: inset 0 -0.2rem 0 $accent; }
  &.hooked { box-shadow: inset 0 -0.2rem 0 var(--bng-off-white); }
  img { width: 2.7rem; height: 2.7rem; }
  b { position: absolute; right: 0.25rem; bottom: 0.1rem; font-size: 0.8rem; font-weight: 700; text-shadow: 0 1px 2px rgba(0, 0, 0, 0.8); }
  i { position: absolute; left: 0.25rem; top: 0.05rem; font-style: normal; font-size: 0.7rem; font-weight: 600; color: $muted; }
  .bare { font-size: 1.1rem; color: $muted; }
}
.cooler {
  display: flex; align-items: center; gap: 0.4rem; min-width: 4rem; font-size: 0.95rem; font-weight: 600;
  img { width: 1.8rem; height: 1.8rem; }
  &.full { color: $red; }
}
.under { font-size: 0.9rem; margin-top: 0.3rem; display: flex; align-items: center; gap: 1rem; padding: 0.2rem 0.9rem;
  background: $panel; border-radius: var(--bng-corners-2); }
.key { display: inline-flex; align-items: center; gap: 0.35rem; }

@keyframes fade { from { opacity: 0; } to { opacity: 1; } }
@keyframes blink { from { opacity: 1; } to { opacity: 0.35; } }
</style>
