<!-- The first start: "How do you want to play?" Just the fishing, or life on the road in three difficulties. Shown once, before anything of the road
begins, and again from the phone's Settings. The game runs on behind it.
Data: 'BeamNGFishingStart' (lua/ge/extensions/beamngFishing/first.lua view); actions: beamngFishing_core.first.choose, .later. -->
<template>
  <div class="st" @click.self="later">
    <div v-if="v" class="st-in" :style="{ zoom }">
      <h1>How do you want to play?</h1>
      <div class="st-two">
        <button class="st-card fish" :class="{ now: v.now === 'fishing' }" @click="choose('fishing')">
          <i class="pic"></i>
          <span class="body">
            <b>Just fishing</b>
            <span>Your own cars and your own money. Find water, cast, make camp, sell what you catch.</span>
            <em>{{ v.now === "fishing" ? "You play this" : "Play" }}</em>
          </span>
        </button>
        <div class="st-card road">
          <i class="pic"></i>
          <span class="body">
            <b>Life on the road</b>
            <span>Everybody has left. You are a robot with an old car, and there is a road to drive. Fish for charge and money, take parts off wrecks, keep the car alive.</span>
            <span class="st-levels">
              <button v-for="l in levels" :key="l.id" :class="{ now: v.now === l.id }" @click="choose(l.id)">
                <b>{{ l.name }}</b><span>{{ l.text }}</span><small v-if="l.money">${{ l.money }} to begin with</small>
                <em>{{ v.now === l.id ? "You play this" : "Play" }}</em>
              </button>
            </span>
          </span>
        </div>
      </div>
      <p>{{ note }} You can change it in the phone (<BngBinding action="beamngFishing_phone" show-unassigned />), under Settings.</p>
    </div>
  </div>
</template>

<script setup>
import { ref, computed, onMounted, onUnmounted } from "vue"
import { useEvents } from "@/services/events"
import { BngBinding } from "@/common/components/base"

const events = useEvents()
const v = ref(null)
const zoom = ref(1)
const fit = () => { zoom.value = Math.max(0.5, Math.min(2.6, window.innerHeight / 1080, window.innerWidth / 1640)) }
const levels = computed(() => (v.value && Array.isArray(v.value.levels) ? v.value.levels : []))
const note = computed(() => {
  if (v.value.noRoad) return "This map has no road for it: life on the road begins on the next one that has."
  if (v.value.waits) return "Your road on this map waits where you left it."
  return "On the road your own cars and money stay as they are."
})

function lua(cmd) {
  if (window.bngApi && window.bngApi.engineLua) window.bngApi.engineLua(`if beamngFishing_core then ${cmd} end`)
}
let done = false
function choose(what) {
  if (done) return
  done = true
  lua(`beamngFishing_core.first.choose('${what}')`)
}
function later() {
  if (done) return
  done = true
  lua("beamngFishing_core.first.later()")
}
function onKey(e) {
  if (!e.repeat && e.key === "Escape") { e.preventDefault(); later() }
}
events.on("BeamNGFishingStart", data => { v.value = data })
onMounted(() => {
  window.addEventListener("keydown", onKey)
  window.addEventListener("resize", fit)
  fit()
  lua("beamngFishing_core.startOpened(true)")
})
onUnmounted(() => {
  window.removeEventListener("keydown", onKey)
  window.removeEventListener("resize", fit)
  lua("beamngFishing_core.startOpened(false)")
})
</script>

<style scoped lang="scss">
$text: var(--bng-off-white);
$dim: rgba(var(--bng-off-white-rgb), 0.78);
$accent: var(--bng-orange-b400);
$orange: var(--bng-orange-500);
$head: Overpass, var(--fnt-defs);
$plate: url("/ui/modules/apps/BeamNGFishingHud/textures/plate.webp");

.st { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; user-select: none; color: $text; font: 400 18px/1.4 var(--fnt-defs);
  background: radial-gradient(ellipse at center, rgba(6, 8, 9, 0.62), rgba(6, 8, 9, 0.9)); }
button { font: inherit; color: inherit; border: 0; background: none; padding: 0; cursor: pointer; text-align: left; }
.st-in { width: 1520px; }
h1 { margin: 0 0 26px; font: 800 44px/1.1 $head; text-align: center; }
p { margin: 24px 0 0; text-align: center; color: $dim; font-size: 17px; }
.st-two { display: grid; grid-template-columns: 1fr 2.35fr; gap: 24px; }
.st-card { display: flex; flex-direction: column; overflow: hidden; border-radius: 8px; background: #1a1d1e $plate; background-size: 576px 576px; box-shadow: inset 0 0 0 1px rgba(255, 255, 255, 0.1), 0 18px 50px rgba(0, 0, 0, 0.5); }
.pic { display: block; height: 330px; background: center / cover no-repeat; }
.fish .pic { background-image: url("/ui/modules/apps/BeamNGFishingHud/start/fishing.jpg"); }
.road .pic { background-image: url("/ui/modules/apps/BeamNGFishingHud/start/road.jpg"); }
.body { flex: 1; display: flex; flex-direction: column; padding: 20px 24px 24px;
  > b { font: 800 30px/1.15 $head; margin-bottom: 8px; }
  > span { color: $dim; } }
em { font: 700 18px/1 $head; padding: 13px 0 11px; margin-top: auto; border-radius: 4px; text-align: center; background: rgba(255, 255, 255, 0.12); color: $text; transition: background 0.12s; }
.fish.st-card:hover { box-shadow: inset 0 0 0 2px $accent, 0 18px 50px rgba(0, 0, 0, 0.5); em { background: $orange; } }
.st-levels { display: grid; grid-template-columns: repeat(3, 1fr); gap: 16px; margin-top: 18px; flex: 1;
  button { display: flex; flex-direction: column; padding: 16px 16px 16px; border-radius: 6px; background: rgba(0, 0, 0, 0.34); box-shadow: inset 0 0 0 1px rgba(255, 255, 255, 0.12); min-height: 196px;
    b { font: 800 23px/1.2 $head; margin-bottom: 4px; color: $text; }
    span { color: $dim; font-size: 17px; line-height: 1.35; }
    small { margin: 8px 0 14px; font-size: 15px; color: $dim; }
    &:hover { box-shadow: inset 0 0 0 2px $accent; em { background: $orange; } } } }
.now em, button.now em { background: rgba(255, 255, 255, 0.05); color: $accent; }
</style>
