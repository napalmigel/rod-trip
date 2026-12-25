<!-- The start window. The first time ever: "How do you want to play?" Just the fishing, or life on the road in three difficulties. From then on, each time a map comes up, "Welcome back"
(page 'back'): on with what you did last, a new road, just fishing; page 'sure' before a new road takes the old one's place. Nothing of the road begins before it's answered; the
phone's Settings open it again. The game runs on behind it. On BeamNG.Earth a second page: "Where do you begin?" (page 'where': on its map, a place drawn for you, here),
and a third if the place has no petrol or no town near ('ask').
Data: 'BeamNGFishingStart' (lua/ge/extensions/beamngFishing/first.lua view, trip/whereto.lua view); actions: beamngFishing_core.first.choose, .later, .where. -->
<template>
  <div class="st" @click.self="v && v.page && v.page !== 'back' ? null : later()">
    <div v-if="v && v.page === 'where'" class="st-in" :style="{ zoom }">
      <h1>Where do you begin?</h1>
      <p v-if="v.word" class="st-word">{{ v.word }}</p>
      <!-- a road with others: right here (or where it began) first; by a friend if you say so -->
      <div v-if="v.with" class="st-back2" :style="{ gridTemplateColumns: v.first === 'here' ? '1.2fr 1.15fr 1fr' : '1.2fr 1fr' }">
        <button v-if="v.first === 'here'" class="st-card go" :disabled="!v.here" @click="v.here && where('here')">
          <i class="pic here"></i>
          <span class="body">
            <b>Right here</b>
            <span v-if="v.here" class="st-place"><strong>{{ v.here.name }}</strong><span>{{ v.here.land }}</span></span>
            <em>{{ v.here ? "Begin" : "World loading" }}</em>
          </span>
        </button>
        <button v-else class="st-card go" @click="where('start')">
          <i class="pic onroad"></i>
          <span class="body">
            <b>Where the road begins</b>
            <span v-if="v.start && v.start.text">{{ v.start.text }}</span>
            <em>Begin</em>
          </span>
        </button>
        <div class="st-card">
          <i class="pic" :class="v.first === 'here' ? 'onroad' : 'anew'"></i>
          <span class="body st-who">
            <b>By a friend</b>
            <button v-for="f in friends" :key="f.id" :disabled="!f.known" @click="where('friend', f.id)"><strong>{{ f.name }}</strong><span>{{ f.text }}</span></button>
            <span v-if="!friends.length">Nobody here</span>
            <button v-if="v.first === 'here' && v.start" @click="where('start')"><strong>Where the road began</strong><span>{{ v.start.text }}</span></button>
          </span>
        </div>
        <div v-if="v.first === 'here'" class="st-card">
          <i class="pic surprise"></i>
          <span class="body">
            <b>Another place</b>
            <span v-if="v.draw" class="st-place" :key="v.draw.name"><strong>{{ v.draw.name }}</strong><span>{{ v.draw.land }}</span></span>
            <span class="st-both">
              <button @click="where('another')"><em class="second">Another</em></button>
              <button @click="where('surprise')"><em class="second">Begin there</em></button>
            </span>
            <button class="st-map" @click="where('map')"><em class="second">Open map</em></button>
          </span>
        </div>
      </div>
      <div v-else class="st-three">
        <button class="st-card" @click="where('map')">
          <svg class="pic map" viewBox="0 0 480 270" preserveAspectRatio="xMidYMid slice" aria-hidden="true">
            <rect width="480" height="270" class="land" />
            <path class="sea" d="M0 0H190C176 34 214 52 196 86S132 120 150 158 96 206 112 270H0Z" />
            <path class="lake" d="M322 176c22-16 60-12 66 6s-24 34-50 30-36-22-16-36Z" />
            <path class="river" d="M480 38C420 58 402 96 372 112S338 150 340 172" />
            <path class="small" d="M214 0C226 60 276 86 270 142S226 214 240 270M270 142C330 128 392 142 480 116M150 158C196 164 232 150 270 142M338 212C330 232 340 250 336 270" />
            <path class="way" d="M196 60C250 40 300 66 338 44S430 8 480 0M196 60C208 116 250 124 270 142S300 220 420 270" />
            <g class="pin"><path d="M270 138c-22-28-34-42-34-60a34 34 0 0 1 68 0c0 18-12 32-34 60Z" /><circle cx="270" cy="77" r="12" /></g>
          </svg>
          <span class="body">
            <b>Pick on the map</b>
            <span>Right-click a place, then <q>Teleport here</q></span>
            <em>Open map</em>
          </span>
        </button>
        <div class="st-card">
          <i class="pic surprise"></i>
          <span class="body">
            <b>Surprise me</b>
            <span v-if="v.draw" class="st-place" :key="v.draw.name"><strong>{{ v.draw.name }}</strong><span>{{ v.draw.land }}</span><small>{{ v.draw.text }}</small></span>
            <span class="st-both">
              <button @click="where('another')"><em class="second">Another</em></button>
              <button @click="where('surprise')"><em>Begin</em></button>
            </span>
          </span>
        </div>
        <button class="st-card" :disabled="!v.here" @click="v.here && where('here')">
          <i class="pic here"></i>
          <span class="body">
            <b>Right here</b>
            <span v-if="v.here" class="st-place"><strong>{{ v.here.name }}</strong><span>{{ v.here.land }}</span></span>
            <span v-if="v.here && v.here.facts" class="st-facts"><span v-for="f in v.here.facts" :key="f.what"><small>{{ f.what }}</small><strong>{{ f.is }}</strong></span></span>
            <em>{{ v.here ? "Begin" : "World loading" }}</em>
          </span>
        </button>
      </div>
      <p><button class="st-back" @click="where('back')">Back</button></p>
    </div>
    <div v-else-if="v && v.page === 'ask'" class="st-in narrow" :style="{ zoom }">
      <div class="st-card">
        <span class="body ask">
          <b>{{ v.ask.name }}</b>
          <span v-if="v.ask.land">{{ v.ask.land }}</span>
          <ul><li v-for="l in askLines" :key="l">{{ l }}</li></ul>
          <span class="st-both">
            <button v-if="v.ask.town" @click="where('town')"><em>Begin in {{ v.ask.town.name }}, {{ v.ask.town.km }} km</em></button>
            <button @click="where('anyway')"><em class="second">Begin here</em></button>
          </span>
        </span>
      </div>
      <p><button class="st-back" @click="where('page')">Another place</button></p>
    </div>
    <!-- somebody who has played before: on with what they did last, everything else beside it -->
    <div v-else-if="v && v.page === 'back'" class="st-in" :style="{ zoom }">
      <h1>Welcome back</h1>
      <div class="st-back2" :style="{ gridTemplateColumns: columns }">
        <template v-for="(card, i) in cards" :key="card">
          <button v-if="card === 'road'" class="st-card" :class="{ go: i === 0 }" @click="choose('continue')">
            <i class="pic onroad" :style="v.road.pic ? { backgroundImage: `url('${v.road.pic}')` } : null"></i>
            <span class="body">
              <b>{{ v.road.title }}</b>
              <span class="st-facts"><span v-for="f in v.road.facts" :key="f.what"><small>{{ f.what }}</small><strong>{{ f.is }}</strong></span></span>
              <em>Continue</em>
            </span>
          </button>
          <div v-else-if="card === 'new'" class="st-card">
            <i class="pic anew"></i>
            <span class="body">
              <b>A new road</b>
              <span>{{ v.road ? "Another car, another place, day 1" : "A robot, an old car, an empty world" }}</span>
              <span class="st-lv"><button v-for="l in levels" :key="l.id" @click="choose(l.id)"><strong>{{ l.name }}</strong><span>{{ l.text }}</span><small v-if="l.money">${{ l.money }}</small></button></span>
            </span>
          </div>
          <button v-else class="st-card" :class="{ go: i === 0 }" @click="choose('fishing')">
            <i class="pic atwater"></i>
            <span class="body">
              <b>Just fishing</b>
              <span v-if="i === 0" class="st-facts"><span v-for="f in v.fish.facts" :key="f.what"><small>{{ f.what }}</small><strong>{{ f.is }}</strong></span></span>
              <span v-else>{{ v.road ? "Own cars, own money. Road kept." : "Own cars, own money" }}</span>
              <em>{{ i === 0 ? "Continue" : "Play" }}</em>
            </span>
          </button>
        </template>
      </div>
      <p><label class="st-check"><input type="checkbox" :checked="!v.each" @change="each(!$event.target.checked)" /> Continue without asking</label></p>
    </div>
    <!-- on a server: its road, for everybody on it, or just fishing -->
    <div v-else-if="v && v.page === 'with'" class="st-in" :style="{ zoom }">
      <h1>Life on the road together</h1>
      <div class="st-back2 with">
        <div v-if="v.road" class="st-card go">
          <i class="pic onroad"></i>
          <span class="body">
            <b>{{ v.road.left ? v.road.left.title : "This server's road" }}</b>
            <span class="st-facts">
              <template v-if="v.road.left"><span v-for="f in v.road.left.facts" :key="f.what"><small>{{ f.what }}</small><strong>{{ f.is }}</strong></span></template>
              <template v-else><span><small>Difficulty</small><strong>{{ v.road.how }}</strong></span><span><small>Your car</small><strong>A first car</strong></span></template>
            </span>
            <button @click="choose('continue')"><em>{{ v.road.was ? "Continue where you left" : "Join" }}</em></button>
          </span>
        </div>
        <div v-else class="st-card go">
          <i class="pic anew"></i>
          <span class="body">
            <b>A new road</b>
            <span>One road for all players. Own car, own money.</span>
            <span class="st-lv"><button v-for="l in levels" :key="l.id" @click="choose(l.id)"><strong>{{ l.name }}</strong><span>{{ l.text }}</span><small v-if="l.money">${{ l.money }}</small></button></span>
          </span>
        </div>
        <div class="st-card">
          <i class="pic atwater"></i>
          <span class="body">
            <b>Just fishing</b>
            <span>Own cars, own money</span>
            <button @click="choose('fishing')"><em>Play</em></button>
          </span>
        </div>
      </div>
      <!-- who's there, and where: to go there is a choice -->
      <div v-if="people.length" class="st-people">
        <span v-for="p in people" :key="p.id"><b>{{ p.name }}</b><small>{{ p.on ? "On the road" : "Fishing" }}</small><i>{{ p.text }}</i>
          <button v-if="v.road && v.road.was && p.known" @click="choose('friend', p.id)">Continue by {{ p.name }}</button></span>
      </div>
    </div>
    <!-- a new road where there is one already -->
    <div v-else-if="v && v.page === 'sure'" class="st-in narrow" :style="{ zoom }">
      <div class="st-card">
        <span class="body ask">
          <b>{{ v.road.title }}</b>
          <span class="st-facts"><span v-for="f in v.road.facts" :key="f.what"><small>{{ f.what }}</small><strong>{{ f.is }}</strong></span></span>
          <span>Deleted for good: this road, its car, everything in it.</span>
          <span class="st-both">
            <button @click="choose('back')"><em>Keep road</em></button>
            <button @click="choose('sure')"><em class="second">Delete, begin new</em></button>
          </span>
        </span>
      </div>
    </div>
    <div v-else-if="v" class="st-in" :style="{ zoom }">
      <h1>How do you want to play?</h1>
      <div class="st-two">
        <button class="st-card fish" :class="{ now: v.now === 'fishing' }" @click="choose('fishing')">
          <i class="pic"></i>
          <span class="body">
            <b>Just fishing</b>
            <span>Own cars, own money. Cast, camp, sell the catch.</span>
            <em>{{ v.now === "fishing" ? "Current" : "Play" }}</em>
          </span>
        </button>
        <div class="st-card road">
          <i class="pic"></i>
          <span class="body">
            <b>Life on the road</b>
            <span>A robot, an old car, an empty world. Fish for charge and money, strip wrecks, keep the car alive.</span>
            <span class="st-levels">
              <button v-for="l in levels" :key="l.id" :class="{ now: v.now === l.id }" @click="choose(l.id)">
                <b>{{ l.name }}</b><span>{{ l.text }}</span><small v-if="l.money">${{ l.money }}</small>
                <em>{{ v.now === l.id ? "Current" : "Play" }}</em>
              </button>
            </span>
          </span>
        </div>
      </div>
      <p>{{ note }} Change later: phone (<BngBinding action="beamngFishing_phone" show-unassigned />), Settings.</p>
    </div>
  </div>
</template>

<script setup>
import { ref, computed, onMounted, onUnmounted } from "vue"
import { useEvents } from "@/services/events"
import { BngBinding } from "@/common/components/base"

const events = useEvents()
const cards = computed(() => (v.value && Array.isArray(v.value.cards) ? v.value.cards : []))
const columns = computed(() => (cards.value.length < 3 ? "1fr 1fr" : cards.value.map(k => ({ road: "1.3fr", new: "1.25fr", fish: "0.95fr" })[k]).join(" ")))
const people = computed(() => (v.value && Array.isArray(v.value.people) ? v.value.people : []))
const friends = computed(() => (v.value && Array.isArray(v.value.friends) ? v.value.friends : []))
const askLines = computed(() => (v.value && v.value.ask && Array.isArray(v.value.ask.lines) ? v.value.ask.lines : []))
const v = ref(null)
const zoom = ref(1)
const fit = () => { zoom.value = Math.max(0.5, Math.min(2.6, window.innerHeight / 1080, window.innerWidth / 1640)) }
const levels = computed(() => (v.value && Array.isArray(v.value.levels) ? v.value.levels : []))
const note = computed(() => {
  if (v.value.noRoad) return "No road on this map."
  if (v.value.waits) return "Road on this map kept."
  return "Own cars and money are kept."
})

function lua(cmd) {
  if (window.bngApi && window.bngApi.engineLua) window.bngApi.engineLua(`if beamngFishing_core then ${cmd} end`)
}
let done = false                 // (a click counts once, until the next page comes)
const id = x => (x === undefined ? "" : `, '${String(x).replace(/[^\w-]/g, "")}'`)      // (a friend's number)
function choose(what, who) {
  if (done) return
  done = true
  lua(`beamngFishing_core.first.choose('${what}'${id(who)})`)
}
// shown at every start, or not
function each(on) { lua(`beamngFishing_core.first.each(${on})`) }
// the second page and its question
function where(what, who) {
  if (done) return
  done = true
  lua(`beamngFishing_core.first.where('${what}'${id(who)})`)
}
function later() {
  if (done) return
  done = true
  lua("beamngFishing_core.first.later()")
}
function onKey(e) {
  if (e.repeat || e.key !== "Escape") return
  e.preventDefault()
  const page = v.value && v.value.page
  if (page === "sure") choose("back")
  else if (page === "where" || page === "ask") where(page === "ask" ? "page" : "back")
  else later()
}
events.on("BeamNGFishingStart", data => { v.value = data; done = false })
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
.st-three { display: grid; grid-template-columns: repeat(3, 1fr); gap: 24px; }
.narrow { width: 760px; }
button.st-card:not(:disabled):hover { box-shadow: inset 0 0 0 2px $accent, 0 18px 50px rgba(0, 0, 0, 0.5); em { background: $orange; } }
button.st-card:disabled { cursor: default; opacity: 0.7; }
.st-three .pic { height: 250px; width: 100%; }
.surprise { background-image: url("/ui/modules/apps/BeamNGFishingHud/start/surprise.jpg"); }
.here { background-image: url("/ui/modules/apps/BeamNGFishingHud/start/here.jpg"); }
.map { .land { fill: #2c3230; } .sea, .lake { fill: #1b2b36; } .river { fill: none; stroke: #1b2b36; stroke-width: 7; }
  .small { fill: none; stroke: #4a524e; stroke-width: 3; } .way { fill: none; stroke: #8d8a78; stroke-width: 5; }
  .pin path { fill: $orange; } .pin circle { fill: #1a1d1e; } }
.st-word { margin: -12px 0 24px; font-size: 20px; color: $text; }
.st-place { display: flex; flex-direction: column; margin-bottom: 18px; color: $dim;
  strong { font: 800 25px/1.2 $head; color: $text; }
  small { margin-top: 8px; font-size: 17px; line-height: 1.4; } }
.st-both { display: flex; gap: 12px; margin-top: auto;
  > button { flex: 1; display: flex; } em { flex: 1; margin: 0; }
  > button:hover em { background: $orange; color: $text; } }
.second { background: rgba(255, 255, 255, 0.12); }
q { quotes: none; color: $text; }
.ask { padding: 32px 36px 32px; ul { margin: 18px 0; padding: 0 0 0 22px; font-size: 20px; line-height: 1.6; } .st-both { margin-top: 26px; em { padding: 15px 16px 13px; background: $orange; } em.second { background: rgba(255, 255, 255, 0.12); } } }
.st-back { padding: 11px 26px 9px; border-radius: 4px; background: rgba(255, 255, 255, 0.1); font: 700 18px/1 $head; color: $text; &:hover { background: rgba(255, 255, 255, 0.2); } }
.st-back2 { display: grid; gap: 24px;
  .pic { height: 330px; width: 100%; } }
.with { grid-template-columns: 1.5fr 1fr; }
.st-back2 .body > button:not(.st-row) { display: flex; margin-top: auto; em { flex: 1; } }
.st-back2 .body > .st-both + .st-map { margin-top: 10px; }
.st-people { display: grid; gap: 10px; margin-top: 24px; padding: 18px 24px; border-radius: 8px; background: #1a1d1e $plate; background-size: 576px 576px;
  > span { display: grid; grid-template-columns: 220px 130px 1fr auto; align-items: baseline; gap: 18px; min-height: 34px; }
  b { font: 700 20px/1.3 $head; } small { color: $dim; font-size: 15px; } i { font-style: normal; color: $dim; }
  button { padding: 10px 18px 8px; border-radius: 4px; background: rgba(255, 255, 255, 0.12); font: 700 16px/1 $head; &:hover { background: rgba(255, 255, 255, 0.22); } } }
.st-back2 .st-who > button { flex-direction: column; margin: 0 0 10px; padding: 12px 16px 10px; border-radius: 4px; background: rgba(255, 255, 255, 0.08); strong { font: 700 20px/1.3 $head; } span { color: $dim; }
  &:hover:not(:disabled) { background: $orange; span { color: $text; } } &:disabled { opacity: 0.5; cursor: default; } }
.onroad { background-image: url("/ui/modules/apps/BeamNGFishingHud/start/road.jpg"); }
.anew { background-image: url("/ui/modules/apps/BeamNGFishingHud/start/here.jpg"); }
.atwater { background-image: url("/ui/modules/apps/BeamNGFishingHud/start/fishing.jpg"); }
.go.st-card { box-shadow: inset 0 0 0 2px rgba(255, 255, 255, 0.22), 0 18px 50px rgba(0, 0, 0, 0.5); em { background: $orange; padding: 17px 0 15px; font-size: 21px; } }
.st-facts { display: grid; grid-template-columns: 1fr 1.5fr; gap: 14px 24px; margin: 8px 0 24px;
  > span { display: flex; flex-direction: column; } small { font-size: 15px; } strong { font: 700 20px/1.3 $head; color: $text; } }
.st-lv { display: flex; flex-direction: column; gap: 10px; margin-top: auto; padding-top: 16px;
  button { display: grid; grid-template-columns: 58px 1fr auto; align-items: center; gap: 12px; padding: 11px 16px 10px; border-radius: 4px; background: rgba(255, 255, 255, 0.1);
    strong { font: 700 19px/1.2 $head; color: $text; } span { color: $dim; font-size: 16px; line-height: 1.3; } small { font: 700 17px/1 $head; color: $text; }
    &:hover { background: $orange; span { color: $text; } } } }
.st-check { cursor: pointer; input { width: 18px; height: 18px; vertical-align: -3px; margin-right: 8px; accent-color: $orange; } }
.now em, button.now em { background: rgba(255, 255, 255, 0.05); color: $accent; }
</style>
