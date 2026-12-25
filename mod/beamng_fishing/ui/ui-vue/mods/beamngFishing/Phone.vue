<!-- The phone (K): what you look up rather than carry, as apps on its screen, held up at the screen's lower right with the
game running on behind it. Market: what you have to sell, the goods, the buyers' orders and the way (MarketApp.vue).
Map: the game's own. Events: what's on near you and round the world (happenings.lua). Forecast: what feeds now, and the
day's curve. Spots: where you caught and what you marked, and where your things are. Species, goals and settings.
It looks like a phone, not like a menu: only the type and the orange are the game's.
Data: 'BeamNGFishingProfile' (.phone: lua/ge/extensions/beamngFishing/phone.lua view); actions: beamngFishing_core's ui*
functions. -->
<template>
  <div class="ph-screen" @click.self="close">
    <div class="ph" :class="{ out: shown }" :style="{ zoom }">
      <i class="ph-side a"></i><i class="ph-side b"></i><i class="ph-side c"></i>
      <div class="ph-glass">
        <!-- the wallpaper: a lake at dusk, a car and a rod by it -->
        <svg v-if="!app" class="ph-wall" viewBox="0 0 390 800" preserveAspectRatio="xMidYMid slice">
          <defs>
            <linearGradient id="phSky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#0d1a2b" /><stop offset=".42" stop-color="#31475f" /><stop offset=".72" stop-color="#c0764a" /><stop offset="1" stop-color="#f4b26a" /></linearGradient>
            <linearGradient id="phSea" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#c98153" /><stop offset=".25" stop-color="#58606c" /><stop offset="1" stop-color="#0b1420" /></linearGradient>
          </defs>
          <rect width="390" height="470" fill="url(#phSky)" />
          <circle cx="262" cy="428" r="30" fill="#ffd9a0" />
          <path d="M0 440 L60 372 L104 412 L168 338 L226 410 L280 380 L338 420 L390 386 V470 H0Z" fill="#40485a" />
          <path d="M0 462 L48 424 L120 452 L190 420 L262 456 L330 432 L390 452 V472 H0Z" fill="#232b38" />
          <rect y="468" width="390" height="332" fill="url(#phSea)" />
          <path d="M236 480 h52 M226 494 h70 M242 509 h42 M232 526 h58 M248 545 h30" stroke="#ffd9a0" stroke-width="3" stroke-linecap="round" opacity=".5" />
          <path d="M0 800 V640 C70 606 150 626 214 660 C280 694 340 700 390 690 V800Z" fill="#070c13" />
          <g fill="#070c13"><path d="M58 624 l10 -23 q3 -6 10 -6 h42 q7 0 12 5 l20 20 24 5 q8 2 8 9 v14 H46 v-16 q0 -7 12 -8Z" /><circle cx="76" cy="649" r="12" /><circle cx="158" cy="649" r="12" /></g>
          <path d="M72 620 l7 -15 q1 -2 4 -2 h16 v17Z M105 603 h13 q3 0 5 2 l15 15 h-33Z" fill="#c98153" opacity=".55" />
          <path d="M206 654 L272 560" stroke="#070c13" stroke-width="2.5" /><path d="M272 560 Q290 600 288 640" stroke="#070c13" stroke-width=".8" fill="none" />
        </svg>

        <div class="ph-status"><b>{{ clock }}</b><i class="ph-isle"></i><span>{{ bites.temp != null ? bites.temp + '°' : '' }}</span><b class="ph-cash">${{ p ? p.money : 0 }}</b></div>

        <!-- home -->
        <div v-if="!app" class="ph-home">
          <button class="ph-w" @click="open('forecast')">
            <span class="ph-wt">{{ bites.word ? cap(bites.kind) + ' forecast' : 'Forecast' }}</span>
            <span class="ph-wb">{{ bites.word || 'No water here' }}</span>
            <svg v-if="bites.word" class="ph-spark" viewBox="0 0 240 60" preserveAspectRatio="none"><path :d="curve(240, 60).area" class="ar" /><path :d="curve(240, 60).line" class="ln" /></svg>
            <span class="ph-ws">{{ bites.turn || 'Stand by the water to see what bites' }}</span>
          </button>
          <button v-if="inNeed" class="ph-w slim need" @click="open('help')"><span class="ph-wt">Need help?</span><span class="ph-wn">{{ inNeed }}</span></button>
          <button v-if="tripNow" class="ph-w slim" @click="open('road')"><span class="ph-wt">{{ tripNow[0] }}</span><span class="ph-wn">{{ tripNow[1] }}</span></button>
          <button v-if="nextEvent && !tripNow" class="ph-w slim" @click="open('events')">
            <span class="ph-wt">{{ nextEvent.heat ? nextEvent.my + ' place · ' + nextEvent.heat + ' min left' : 'Event · ' + nextEvent.where }}</span><span class="ph-wn">{{ nextEvent.title }}</span>
          </button>
          <button v-if="nextGoal" class="ph-w slim" @click="open('goals')">
            <span class="ph-wt">Next goal · ${{ nextGoal.pay }}</span><span class="ph-wn">{{ nextGoal.title }}</span>
          </button>
          <div class="ph-grid">
            <button v-for="a in grid" :key="a.id" class="ph-app" @click="open(a.id)"><i :style="{ background: a.bg }"><BngIcon :type="a.icon" /><em v-if="a.id === 'help' && inNeed">!</em></i>{{ a.name }}</button>
          </div>
          <div class="ph-dock">
            <button v-for="a in DOCK" :key="a.id" class="ph-app" @click="open(a.id)"><i :style="{ background: a.bg }"><BngIcon :type="a.icon" /></i>{{ a.name }}</button>
          </div>
        </div>

        <!-- an app -->
        <div v-else class="ph-page" :key="app + (sub || '')">
          <button class="ph-back" @click="sub ? (sub = null) : open(null)"><svg viewBox="0 0 12 20"><path d="M10 2 L2 10 L10 18" /></svg>{{ sub ? title : 'Home' }}</button>
          <h1 v-if="!sub || sub === 'controls'">{{ sub ? 'Controls' : title }}</h1>

          <RoadApp v-if="app === 'road'" :trip="ph.trip" @settings="open('settings')" @do="(what, arg) => call(`uiTrip(${quoted(what)}${arg ? ', ' + quoted(arg) : ''})`)" />

          <HelpApp v-else-if="app === 'help'" :trip="ph.trip" @do="(what, arg) => call(`uiTrip(${quoted(what)}${arg ? ', ' + quoted(arg) : ''})`)" />

          <CarsApp v-else-if="app === 'cars'" :trip="ph.trip && ph.trip.career" @do="(what, arg) => call(`uiTrip(${quoted(what)}${arg ? ', ' + quoted(arg) : ''})`)" />

          <MarketApp v-else-if="app === 'market'" :phone="ph" :searching="!!(p.market && p.market.searching)" @settings="open('settings')" @call="call" />

          <template v-else-if="app === 'events'">
            <template v-if="!sub">
              <button v-if="running" class="ph-hero ev" @click="sub = running.id"><span>{{ running.title }} · {{ running.heat }} min left</span><b>{{ running.my }}</b><span>of {{ running.table.length }} · {{ mineOf(running) }}</span></button>
              <template v-for="g in eventGroups" :key="g.name">
                <div class="ph-lab out">{{ g.name }}</div>
                <div class="ph-list">
                  <div v-for="e in g.list" :key="e.id" class="ph-li tap" @click="sub = e.id">
                    <img :src="fish(e.fish)" />
                    <span class="ph-t">{{ e.title }}<small>{{ e.place }}</small></span>
                    <span class="ph-far" :class="{ on: e.at }">{{ e.done ? e.my : e.where }}<small>{{ e.done ? 'finished' : e.ends + ' left' }}</small></span>
                  </div>
                </div>
              </template>
              <p v-if="!evs.length" class="ph-note">No events nearby yet. Check again later.</p>
              <div v-if="ev.onMap" class="ph-list"><div class="ph-li tap" @click="call(`uiEventMap(${!ev.map})`)"><span class="ph-t">Show events on the map<small>Click one there to set the route</small></span><span class="ph-switch" :class="{ on: ev.map }"><i></i></span></div></div>
              <template v-if="results.length">
                <div class="ph-lab out">Your results</div>
                <div class="ph-list"><div v-for="(r, i) in results" :key="i" class="ph-li"><span class="ph-t">{{ r.title }}<small>{{ [r.where, r.score, r.ago].join(' · ') }}</small></span><span class="ph-v">{{ r.place }}<small v-if="r.prize">${{ r.prize }}</small></span></div></div>
              </template>
            </template>
            <div v-else-if="evOne" class="ph-ev">
              <img :src="fish(evOne.fish)" />
              <h1>{{ evOne.title }}</h1>
              <p class="ph-dim">{{ [evOne.place, evOne.venue, evOne.town].filter(Boolean).join(', ') }}</p>
              <div class="ph-chips"><span class="ph-chip" :class="{ on: evOne.at }">{{ evOne.where }}</span><span v-if="!evOne.done" class="ph-chip">{{ evOne.heat ? evOne.heat + ' min left' : 'Ends in ' + evOne.ends }}</span></div>
              <p class="ph-say">{{ evOne.text }}</p>
              <div v-if="evOne.contest" class="ph-stats"><span v-for="(v, k) in arr(evOne.prizes)" :key="k"><b>${{ v }}</b>{{ ['first', 'second', 'third'][k] }}</span></div>
              <div v-else-if="evOne.prize" class="ph-stats two"><span><b>${{ evOne.prize }}</b>per tag</span><span><b>{{ evOne.tags }}</b>tags left</span></div>
              <div v-else-if="evOne.asks" class="ph-stats two"><span><b>×{{ evOne.asks.mult }}</b>market price</span><span><b>{{ evOne.asks.count }}</b>wanted</span></div>
              <div v-else class="ph-stats two"><span><b>×{{ evOne.rate }}</b>bites</span><span><b>{{ evOne.share }} %</b>{{ nameOf(evOne.fish) }}</span></div>
              <template v-if="evOne.contest && !evOne.done && !evOne.heat">
                <button v-if="evOne.join" class="ph-btn main" @click="call(`uiEventJoin(${quoted(evOne.id)})`)">Check in · ${{ evOne.fee }}</button>
                <p class="ph-note">Entry ${{ evOne.fee }}. 20 minutes from check-in, against nine others. A fish counts when you land it.<template v-if="evOne.at && !evOne.join"> {{ evOne.why }}.</template></p>
              </template>
              <button v-if="evOne.gps && !evOne.at && !evOne.world" class="ph-btn main" @click="call(`uiEventGps(${quoted(evOne.id)})`)">Set route</button>
              <template v-if="evOne.world && !evOne.at && evOne.gps">
                <button class="ph-btn main" @click="call(`uiEventTravel(${quoted(evOne.id)})`)">{{ ev.trip === evOne.id ? 'Cancel trip' : 'Travel there' }}</button>
                <p class="ph-note">{{ ev.trip === evOne.id ? 'Get in your car to travel.' : 'You travel by car, with everything in it.' }}</p>
              </template>
              <div v-if="arr(evOne.table).length" class="ph-list">
                <div v-for="r in evOne.table" :key="r.n" class="ph-li score" :class="{ me: r.me }"><b>{{ r.n }}</b><span class="ph-t">{{ r.name }}</span><span class="ph-v">{{ r.score }}</span></div>
              </div>
              <div v-if="evOne.real" class="ph-card real"><div class="ph-lab">In real life</div>{{ evOne.real }}<small v-if="evOne.as">In the game: {{ nameOf(evOne.fish) }} instead of {{ evOne.as }}.</small></div>
            </div>
            <p v-else class="ph-note">Event over.</p>
          </template>

          <template v-else-if="app === 'forecast'">
            <template v-if="bites.word">
              <div class="ph-now"><b>{{ bites.word }}</b><span>{{ [cap(bites.kind), bites.temp != null ? bites.temp + '°' : null, bites.rain ? 'rain helps' : null].filter(Boolean).join(' · ') }}</span></div>
              <div class="ph-card">
                <svg class="ph-day" viewBox="0 0 320 110">
                  <path :d="curve(320, 90).area" class="ar" /><path :d="curve(320, 90).line" class="ln" />
                  <line :x1="nowAt.x" :x2="nowAt.x" y1="0" y2="90" class="nw" /><circle :cx="nowAt.x" :cy="nowAt.y" r="5" class="dt" />
                  <text v-for="h in [0, 6, 12, 18, 24]" :key="h" :x="Math.max(10, Math.min(310, (h / 24) * 320))" y="107">{{ String(h).padStart(2, '0') }}</text>
                </svg>
                <small>{{ bites.turn }}</small>
              </div>
              <div class="ph-lab out">Feeding now</div>
              <div class="ph-list">
                <div v-for="f in arr(bites.feeding)" :key="f.id" class="ph-li" :class="{ unknown: !f.known }">
                  <img :src="fish(f.id)" />
                  <span class="ph-t">{{ f.known ? f.name : 'Not caught yet' }}<small v-if="f.known">{{ likes(f.id) ? 'Likes ' + likes(f.id).toLowerCase() : 'Takes any bait' }}</small></span>
                  <span class="ph-share"><i :style="{ width: Math.max(6, 100 * f.share) + '%' }"></i></span>
                </div>
              </div>
            </template>
            <p v-else class="ph-note">No water nearby. Stand by the water to see what bites.</p>
          </template>

          <template v-else-if="app === 'spots'">
            <button class="ph-btn main" @click="call('uiPinHere()')">Save this spot</button>
            <template v-if="pinned.length">
              <div class="ph-lab out">Saved</div>
              <div class="ph-list">
                <div v-for="s in pinned" :key="'p' + s.id" class="ph-li">
                  <span class="ph-t">{{ s.name }}<small>{{ [s.dist ? s.dist + ' ' + (s.dir || '') : 'Elsewhere', s.what].filter(Boolean).join(' · ') }}</small></span>
                  <button v-if="p.gps && s.gps" class="ph-mini" @click="call(`uiGpsTo(${s.id})`)">Route</button><button class="ph-mini off" @click="call(`uiUnpin(${s.id})`)">Remove</button>
                </div>
              </div>
            </template>
            <template v-if="mine.length">
              <div class="ph-lab out">Your items</div>
              <div class="ph-list"><div v-for="(t, i) in mine" :key="i" class="ph-li"><img :src="ICONS + t.icon + '.png'" /><span class="ph-t">{{ t.name }}<small>{{ t.where }}</small></span></div></div>
            </template>
            <template v-if="recent.length">
              <div class="ph-lab out">Recent catches</div>
              <div class="ph-list">
                <div v-for="c in recent" :key="'c' + c.index" class="ph-li">
                  <span class="ph-t">{{ c.name }}<small>{{ [c.detail, c.dist ? c.dist + ' ' + (c.dir || '') : null, c.ago].filter(Boolean).join(' · ') }}</small></span>
                  <button v-if="c.canPin && !c.pinned" class="ph-mini" @click="call(`uiPinCatch(${c.index})`)">Save</button>
                </div>
              </div>
            </template>
          </template>

          <template v-else-if="app === 'species'">
            <template v-if="!sub">
              <p class="ph-note">{{ caught }} of {{ kinds }} caught · {{ p.totals.trophy || 0 }} trophies · {{ p.totals.gold || 0 }} golden</p>
              <div class="ph-dex">
                <button v-for="j in arr(p.journal)" :key="j.id" :class="{ unknown: !j.caught, gold: j.gold }" @click="sub = j.id">
                  <img :src="fish(j.id + (j.gold ? '_gold' : ''))" /><b>{{ j.caught ? j.name : cap(j.tier) }}</b><small>{{ j.caught ? j.best : cap(j.kinds) }}</small>
                </button>
              </div>
            </template>
            <div v-else-if="one" class="ph-one" :class="{ unknown: !one.caught }">
              <img :src="fish(one.id + (one.gold ? '_gold' : ''))" /><h1>{{ one.caught ? one.name : 'Not caught yet' }}</h1><span class="ph-dim">{{ cap(one.tier) }}</span>
              <div class="ph-list"><div v-for="r in oneRows" :key="r[0]" class="ph-li"><span class="ph-t">{{ r[0] }}</span><span class="ph-v">{{ r[1] }}</span></div></div>
            </div>
          </template>

          <template v-else-if="app === 'goals'">
            <div class="ph-stats"><span><b>{{ goals.filter(g => g.done).length }}/{{ goals.length }}</b>goals</span><span><b>{{ p.totals.fish || 0 }}</b>caught</span><span><b>${{ p.totals.earned || 0 }}</b>earned</span></div>
            <div class="ph-list">
              <div v-for="g in goals" :key="g.title" class="ph-li goal" :class="{ done: g.done }">
                <i class="ph-tick"><svg v-if="g.done" viewBox="0 0 16 16"><path d="M3 8.5 L6.5 12 L13 4.5" /></svg></i>
                <span class="ph-t">{{ g.title }}<small v-if="!g.done">{{ g.text }}</small><span v-if="!g.done && g.of > 1" class="ph-meter"><i :style="{ width: (100 * g.n) / g.of + '%' }"></i></span></span>
                <span class="ph-v">${{ g.pay }}</span>
              </div>
            </div>
          </template>

          <template v-else-if="app === 'settings'">
            <template v-if="!sub">
              <div class="ph-list"><div class="ph-li tap" @click="call('first.ask()')"><span class="ph-t">Life on the road<small>{{ p.road ? cap(p.roadHard) + " · faults, finds and prices" : "Off · only fishing, with your own cars and money" }}</small></span><svg class="ph-go" viewBox="0 0 12 20"><path d="M2 2 L10 10 L2 18" /></svg></div></div>
              <div class="ph-lab out">Fishing</div>
              <div class="ph-seg"><button v-for="d in ['relaxed', 'normal', 'hard']" :key="d" :class="{ on: p.difficulty === d }" @click="option('difficulty', d)">{{ cap(d) }}</button></div>
              <p class="ph-note">How long fish take to bite, and how fast you must strike.</p>
              <div class="ph-list">
                <div v-for="o in OPTIONS.filter(o => !o.road || p.road)" :key="o.id" class="ph-li tap" @click="option(o.id, !p[o.id])"><span class="ph-t">{{ o.name }}<small>{{ o.text }}</small></span><span class="ph-switch" :class="{ on: p[o.id] }"><i></i></span></div>
                <div class="ph-li tap" @click="sub = 'controls'"><span class="ph-t">Controls</span><svg class="ph-go" viewBox="0 0 12 20"><path d="M2 2 L10 10 L2 18" /></svg></div>
              </div>
              <div class="ph-lab out">On a server, other players can use</div>
              <div class="ph-seg"><button v-for="d in SHARE" :key="d.id" :class="{ on: p.share === d.id }" @click="option('share', d.id)">{{ d.name }}</button></div>
              <p class="ph-note">{{ (SHARE.find(d => d.id === p.share) || SHARE[1]).text }}</p>
            </template>
            <template v-else>
              <div class="ph-list"><div v-for="(k, i) in KEYS.filter(k => !k.road || p.road)" :key="i" class="ph-li"><span class="ph-t key">{{ k.t }}</span><span class="ph-binds"><BngBinding v-for="a in k.a" :key="a" :action="a" show-unassigned /></span></div></div>
              <p class="ph-note">Change keys in Options › Controls › Gameplay.</p>
            </template>
          </template>
        </div>

        <div v-if="said" class="ph-toast">{{ said }}</div>
        <button class="ph-bar" title="Home" @click="app ? open(null) : close()"><i></i></button>
      </div>
    </div>
  </div>
</template>

<script setup>
import { ref, computed, onMounted, onUnmounted } from "vue"
import { useEvents } from "@/services/events"
import { BngBinding, BngIcon, icons } from "@/common/components/base"
import RoadApp from "./RoadApp.vue"
import HelpApp from "./HelpApp.vue"
import MarketApp from "./MarketApp.vue"
import CarsApp from "./CarsApp.vue"

const ICONS = "/ui/modules/apps/BeamNGFishingHud/icons/"
const DOCK = [
  { id: "map", name: "Map", icon: icons.GPSSolid, bg: "linear-gradient(#5fb4f0, #2674c4)" },
  { id: "market", name: "Market", icon: icons.shoppingCart, bg: "linear-gradient(#ffa24a, #f26a10)" },
  { id: "forecast", name: "Forecast", icon: icons.eyeWaves, bg: "linear-gradient(#3fc6c0, #15807f)" },
  { id: "spots", name: "Spots", icon: icons.mapPoint, bg: "linear-gradient(#f2705f, #c73a35)" },
]
const GRID = [
  { id: "road", name: "Road", icon: icons.road, bg: "linear-gradient(#b98253, #6e4427)" },
  { id: "events", name: "Events", icon: icons.cup, bg: "linear-gradient(#a884f3, #6a45c9)" },
  { id: "species", name: "Species", icon: icons.bookOpened, bg: "linear-gradient(#69c46f, #2f8a45)" },
  { id: "goals", name: "Goals", icon: icons.medal, bg: "linear-gradient(#f7ce55, #d69a13)" },
  { id: "settings", name: "Settings", icon: icons.cogSolid, bg: "linear-gradient(#9aa1aa, #5c636d)" },
]
// (on the road only, and first: the way out of everything)
const HELP = { id: "help", name: "Help", icon: icons.tow, bg: "linear-gradient(#ff7466, #c12f24)" }
const CARS = { id: "cars", name: "Cars", icon: icons.car, bg: "linear-gradient(#7fa3c7, #3c5f86)" }      // (the road's too: cars for money)
const OPTIONS = [
  { id: "hints", name: "Control hints", text: "Short reminders of the keys" },
  { id: "mouseLook", name: "Free mouse look", text: "Off: hold the right mouse button to look around" },
  { id: "remoteShop", name: "Sell and buy anywhere", text: "Off: only at markets and gas stations" },
  { id: "sounds", name: "Sounds", text: "Water, reel and signal sounds" },
  { id: "each", name: "Ask at every start", text: "Off: your last game continues by itself" },
  { id: "modCars", road: true, name: "Mod cars as wrecks", text: "Your installed mod cars can appear as wrecks in areas you have not visited yet" },
  { id: "detector", road: true, name: "Sound near wanted parts", text: "Off: only the dial next to your charge shows the direction" },
]
const SHARE = [
  { id: "nothing", name: "Nothing", text: "Others only get what you give them." },
  { id: "fish and camp", name: "Fish & camp", text: "Others can take fish and firewood you put down, put fish in your cooler, and use your fire, lantern and chair." },
  { id: "everything", name: "Everything", text: "Others can also take your rods, reels, bait and camp gear. Never your cooler." },
]
const A = "beamngFishing_"
const KEYS = [
  { a: [A + "slot1", A + "slot8"], t: "Hotbar: take out the item. Same number again: put it away" },
  { a: [A + "use"], t: "Hold to swing, let go to cast. Click at a bite. Hold to reel" },
  { a: [A + "wheel"], t: "Next bait. With a fish on: the drag" },
  { a: [A + "cancel"], t: "Reel in the line" },
  { a: [A + "toggleRod"], t: "Rod out or away" },
  { a: [A + "grab"], t: "Take an item. Click again: put it down where you look. With a tool: hold to work. Empty hands on soft ground: hold to dig. Boat: pull it, let go" },
  { a: [A + "throw"], t: "Throw the item in your hands. Put down a tool" },
  { a: [A + "rotate"], t: "Hold: turn the item in your hands" },
  { a: [A + "take"], t: "Open, use or put away what you look at. Carrying an item: put it in the car. Boat: inflate it by the water, pack it" },
  { a: [A + "away"], t: "Put away the item in your hands, or the rod" },
  { a: [A + "carUse", A + "carPick"], t: "At a car, with empty hands: take out an item, choose which one" },
  { a: [A + "drop"], t: "Drop the rod, or the bait on the hook" },
  { a: ["toggleWalkingMode"], t: "Get in the boat, get out at the bank. It drives with your car's keys" },
  { a: ["parkingbrake_toggle"], t: "Boat: anchor" },
  { a: [A + "menu"], t: "Backpack, and what is near you" },
  { a: [A + "phone"], t: "This phone" },
  { a: [A + "lamp"], t: "Lamp, on foot" },
  { a: [A + "plug"], t: "Plug in or unplug: car lighter, reactor, charging post. Hold in a parked car: sleep until dawn or dusk", road: true },
  { a: ["reset_physics"], t: "Stuck: recover car. Map glitch: restore car", road: true },
  { a: [A + "radio"], t: "Car radio: next station, off", road: true },
]

const events = useEvents()
const p = ref(null)
const app = ref(null)
const sub = ref(null)             // (a page inside the app: a species, the controls)
const shown = ref(false)
const now = ref(new Date())
const zoom = ref(1)               // (as tall as 3/4 of the screen, whatever its size)
const fit = () => { zoom.value = Math.max(0.7, Math.min(2.6, window.innerHeight / 1090)) }
let appSet = false, timer = null

const arr = v => (Array.isArray(v) ? v : [])          // (an empty Lua table arrives as {})
const cap = t => (t ? t.charAt(0).toUpperCase() + t.slice(1) : "")
const fish = id => ICONS + "fish_" + id + ".png"
const quoted = s => "'" + String(s).replace(/\\/g, "\\\\").replace(/'/g, "\\'") + "'"
function lua(cmd) {
  if (window.bngApi && window.bngApi.engineLua) window.bngApi.engineLua(`if beamngFishing_core then ${cmd} end`)
}
const call = fn => lua(`beamngFishing_core.${fn}`)
const close = () => call("uiClose()")
const option = (k, v) => call(`setOption('${k}', ${typeof v === "string" ? quoted(v) : v})`)
function open(id) {
  if (id === "map") { call("uiMap()"); return }        // (the game's own map; the phone goes away)
  app.value = id
  sub.value = null
  if (id === "events") call("uiEvents()")              // (they begin with the first look)
}

const ph = computed(() => (p.value && p.value.phone) || {})
const bites = computed(() => ph.value.bites || {})
const likes = id => (ph.value.likes || {})[id]
// the events: one on now first, the near ones, those round the world
const ev = computed(() => ph.value.events || {})
const evs = computed(() => arr(ev.value.list))
const results = computed(() => arr(ev.value.results))
const running = computed(() => evs.value.find(e => e.heat))
const evOne = computed(() => evs.value.find(e => e.id === sub.value))
const eventGroups = computed(() => [{ name: "Near you", list: evs.value.filter(e => !e.world) }, { name: "Around the world", list: evs.value.filter(e => e.world) }].filter(g => g.list.length))
const nextEvent = computed(() => running.value || evs.value.find(e => !e.world && !e.done))
// the road you're on
const tripNow = computed(() => {
  const t = (ph.value.trip && ph.value.trip.career) || {}
  if (t.goal) return [`On the road · ${t.log.km} km`, `${t.goal.name}, ${t.goal.d}`]
  if (t.on) return ["End of the road", "Start the next road"]
  return null
})
const mineOf = e => (arr(e.table).find(r => r.me) || {}).score
const nameOf = id => ((arr(p.value && p.value.journal).find(j => j.id === id) || {}).name || "").toLowerCase()
const pinned = computed(() => arr(p.value && p.value.spots && p.value.spots.pinned))
const recent = computed(() => arr(p.value && p.value.spots && p.value.spots.recent).slice(0, 12))
const onRoad = computed(() => !!(ph.value.trip && ph.value.trip.career && ph.value.trip.career.on))
const inNeed = computed(() => onRoad.value && (ph.value.trip.career.help || {}).why)
const grid = computed(() => (onRoad.value ? [GRID[0], HELP, CARS, ...GRID.slice(1)] : GRID))
const title = computed(() => ([...DOCK, ...GRID, HELP, CARS].find(a => a.id === app.value) || {}).name)
// where your things are: the containers, the boat, the cars with things in them
const mine = computed(() => {
  const v = p.value, out = []
  if (!v) return out
  for (const b of arr(v.boxes)) if (b.owned && b.where) out.push({ icon: b.kind, name: b.name, where: cap(b.where.replace(/^.*?[:,] /, "")) })
  if (v.boat && v.boat.where) out.push({ icon: "camp_boat", name: "Boat", where: cap(v.boat.where.replace(/^.*?[:,] /, "")) })
  for (const c of arr(v.cars)) {
    const n = arr(c.things).length
    if (n) out.push({ icon: c.things[0].icon, name: c.name, where: `${n} item${n === 1 ? "" : "s"} · ${c.where}` })
  }
  return out
})
// the game world's clock (else yours)
const hourNow = computed(() => (bites.value.hour == null ? now.value.getHours() + now.value.getMinutes() / 60 : bites.value.hour % 24))
const clock = computed(() => {
  const m = Math.floor(hourNow.value * 60)
  return String(Math.floor(m / 60)).padStart(2, "0") + ":" + String(m % 60).padStart(2, "0")
})
const goals = computed(() => [...arr(ph.value.goals)].sort((a, b) => (a.done ? 1 : 0) - (b.done ? 1 : 0)))
const nextGoal = computed(() => goals.value.find(g => !g.done))
const kinds = computed(() => arr(p.value && p.value.journal).filter(j => !j.junk).length)
const caught = computed(() => arr(p.value && p.value.journal).filter(j => !j.junk && j.caught).length)
const one = computed(() => arr(p.value && p.value.journal).find(j => j.id === sub.value))
const oneRows = computed(() => {
  const j = one.value, out = [["Lives in", cap(j.kinds)], ["Feeds", cap(j.hours)]]
  if (j.caught) out.push(["Caught", j.count], ["Best", j.best])
  if (j.caught && j.bestPlace) out.push(["Where", j.bestPlace])
  if (j.caught && !j.junk) out.push(["Trophy from", j.trophyKg], ["Likes", likes(j.id) || "Any bait"])
  return out
})

// the day's curve (24 values 0..1, each hour's middle), smoothed through its points
const points = (w, h) => arr(bites.value.day).map((v, i) => [((i + 0.5) / 24) * w, h - 4 - v * (h - 12)])
function curve(w, h) {
  const q = points(w, h)
  if (!q.length) return { line: "", area: "" }
  let d = `M0 ${q[0][1]} L${q[0][0]} ${q[0][1]}`
  for (let i = 1; i < q.length; i++) {
    const mx = (q[i - 1][0] + q[i][0]) / 2
    d += ` C${mx} ${q[i - 1][1]} ${mx} ${q[i][1]} ${q[i][0]} ${q[i][1]}`
  }
  d += ` L${w} ${q[q.length - 1][1]}`
  return { line: d, area: d + ` V${h} H0Z` }
}
const nowAt = computed(() => {
  const q = points(320, 90), x = (hourNow.value / 24) * 320
  if (!q.length) return { x, y: 90 }
  const i = q.findIndex(e => e[0] >= x)
  if (i <= 0) return { x, y: i === 0 ? q[0][1] : q[q.length - 1][1] }
  const t = (x - q[i - 1][0]) / (q[i][0] - q[i - 1][0]), s = t * t * (3 - 2 * t)
  return { x, y: q[i - 1][1] + (q[i][1] - q[i - 1][1]) * s }
})

function onKey(e) {
  if (e.repeat) return
  if (e.key === "Escape" || e.key === "k" || e.key === "K") { e.preventDefault(); close() }
  else if (e.key === "Backspace" && app.value) { e.preventDefault(); if (sub.value) sub.value = null; else open(null) }
}
// why something didn't go: said for a few seconds (the next view of the profile comes without it)
const said = ref(null)
let sayTimer = null
function say(text) {
  said.value = text
  clearTimeout(sayTimer)
  sayTimer = setTimeout(() => { said.value = null }, 3500)
}
events.on("BeamNGFishingProfile", data => {
  if (data && data.error) say(data.error)
  p.value = data
  if (!appSet && data && data.phone) {
    appSet = true
    if (data.phone.app) app.value = data.phone.app
  }
})
onMounted(() => {
  window.addEventListener("keydown", onKey)
  window.addEventListener("resize", fit)
  fit()
  timer = setInterval(() => { now.value = new Date() }, 5000)
  call("phoneOpened(true)")
  requestAnimationFrame(() => { shown.value = true })
})
onUnmounted(() => {
  window.removeEventListener("keydown", onKey)
  window.removeEventListener("resize", fit)
  clearInterval(timer)
  clearTimeout(sayTimer)
  call("phoneOpened(false)")
})
</script>

<style scoped lang="scss">
$orange: var(--bng-orange-500);
$green: #6fd08c;
$dim: rgba(235, 238, 245, 0.56);
$card: #1d1f23;
$rule: rgba(255, 255, 255, 0.08);
$head: Overpass, var(--fnt-defs);

.ph-screen { position: absolute; inset: 0; font: 400 16px/1.35 var(--fnt-defs); color: #f3f4f6; user-select: none; }
button { font: inherit; color: inherit; border: 0; background: none; padding: 0; cursor: pointer; text-align: inherit; }
small { display: block; font-size: 13.5px; line-height: 1.35; color: $dim; font-weight: 400; }

/* the phone: a metal frame, a black rim, the glass */
.ph {
  position: absolute; right: 44px; bottom: 30px; width: 392px; height: 812px; box-sizing: border-box; padding: 11px; border-radius: 58px;
  background: #050506; box-shadow: 0 0 0 2px #17181b, 0 0 0 5px #6d7178, 0 0 0 6px #2b2d31, 0 30px 70px rgba(0, 0, 0, 0.55);
  transform: translateY(112%) rotate(3deg); transition: transform 0.28s cubic-bezier(0.2, 0.9, 0.3, 1);
  &.out { transform: none; }
}
.ph-side { position: absolute; width: 4px; background: #595d64; border-radius: 2px;
  &.a { left: -9px; top: 168px; height: 58px; } &.b { left: -9px; top: 238px; height: 58px; } &.c { right: -9px; top: 196px; height: 88px; } }
.ph-glass { position: relative; height: 100%; border-radius: 47px; overflow: hidden; background: #0c0d0f; display: flex; flex-direction: column; }
.ph-wall { position: absolute; inset: 0; width: 100%; height: 100%; }
.ph-status { position: relative; z-index: 2; flex: none; height: 50px; display: flex; align-items: center; gap: 10px; padding: 6px 28px 0 32px; font-size: 15px;
  b { font-weight: 700; } span { margin-left: auto; font-weight: 600; } .ph-cash { color: $green; } }
.ph-isle { position: absolute; left: 50%; top: 11px; width: 104px; height: 30px; margin-left: -52px; border-radius: 15px; background: #000; }

/* home */
.ph-home { position: relative; flex: 1; min-height: 0; display: flex; flex-direction: column; gap: 14px; padding: 14px 20px 26px; }
.ph-w { position: relative; display: flex; flex-direction: column; padding: 16px 18px; border-radius: 26px; background: rgba(14, 20, 30, 0.58); overflow: hidden;
  &:hover { background: rgba(14, 20, 30, 0.72); } &.slim { padding: 13px 18px; } }
.ph-wt { font-size: 13.5px; font-weight: 600; color: rgba(255, 255, 255, 0.72); }
.ph-wb { font: 800 38px/1.12 $head; }
.ph-wn { font-size: 17px; font-weight: 600; }
.ph-ws { font-size: 14px; color: rgba(255, 255, 255, 0.78); }
.ph-spark { width: 100%; height: 60px; margin: 8px 0; }
.ar { fill: var(--bng-orange-500); opacity: 0.28; }
.ln { fill: none; stroke: var(--bng-orange-b400); stroke-width: 2.5; vector-effect: non-scaling-stroke; }
.ph-w.need { background: rgba(165, 45, 34, 0.82); }
.ph-grid { display: grid; grid-template-columns: repeat(4, 1fr); gap: 18px 8px; margin-top: 8px; }
.ph-app { display: flex; flex-direction: column; align-items: center; gap: 6px; font-size: 13px; font-weight: 500; text-shadow: 0 1px 3px rgba(0, 0, 0, 0.6);
  > i { width: 62px; height: 62px; border-radius: 17px; display: flex; align-items: center; justify-content: center; font-size: 34px; text-shadow: none;
    box-shadow: 0 3px 8px rgba(0, 0, 0, 0.35); transition: transform 0.1s; }
  > i { position: relative; } em { position: absolute; top: -6px; right: -6px; width: 23px; height: 23px; border-radius: 50%; background: #fff; color: #c12f24; font: 800 16px/23px $head; text-align: center; }
  &:hover > i { transform: scale(1.07); } &:active > i { transform: scale(0.95); } }
.ph-dock { display: grid; grid-template-columns: repeat(4, 1fr); margin: auto -8px 0; padding: 13px 6px 10px; border-radius: 32px; background: rgba(255, 255, 255, 0.17); }

/* an app's page */
.ph-page { flex: 1; min-height: 0; overflow-y: auto; padding: 2px 18px 34px; animation: ph-in 0.18s ease-out;
  &::-webkit-scrollbar { width: 0; }
  h1 { margin: 2px 4px 14px; font: 800 33px/1.12 $head; } }
@keyframes ph-in { from { opacity: 0; transform: translateX(26px); } }
.ph-back { display: flex; align-items: center; gap: 6px; height: 34px; padding: 0 4px; color: var(--bng-orange-b400); font-size: 16px; font-weight: 500;
  svg { width: 10px; height: 17px; } path { fill: none; stroke: currentColor; stroke-width: 2.6; stroke-linecap: round; stroke-linejoin: round; }
  &:hover { opacity: 0.75; } }
.ph-note { margin: 10px 6px 14px; font-size: 14px; line-height: 1.42; color: $dim; }
.ph-dim { color: $dim; }
.ph-lab { margin: 14px 0 2px; font-size: 13.5px; font-weight: 600; color: $dim; &.out { margin: 20px 6px 8px; } }
.ph-card { background: $card; border-radius: 22px; padding: 16px; margin-bottom: 12px; }
.ph-row { display: flex; align-items: flex-start; gap: 10px; .ph-t { font-size: 18px; } }
.ph-t { flex: 1; min-width: 0; font-weight: 600; line-height: 1.28; &.key { font-weight: 400; font-size: 14.5px; } }
.ph-chip { flex: none; padding: 5px 11px; border-radius: 14px; font-size: 13.5px; font-weight: 600; background: rgba(255, 255, 255, 0.1); &.on { background: $orange; } }
.ph-btn { display: block; width: 100%; box-sizing: border-box; margin-top: 10px; padding: 13px; border-radius: 15px; text-align: center; font-weight: 600; background: rgba(255, 255, 255, 0.1);
  &:hover { background: rgba(255, 255, 255, 0.18); }
  &.main { background: $orange; margin-top: 0; &:hover { background: var(--bng-orange-b400); } } }
.ph-hero { display: flex; flex-direction: column; padding: 18px 20px; margin-bottom: 12px; border-radius: 22px; background: linear-gradient(135deg, #2f8a45, #1c5a3b); font-size: 14.5px;
  span { color: rgba(255, 255, 255, 0.85); } b { font: 800 40px/1.15 $head; } }

/* lists */
.ph-list { border-radius: 20px; overflow: hidden; background: $card; margin-bottom: 12px; }
.ph-li { display: flex; align-items: center; gap: 12px; min-height: 34px; padding: 10px 16px;
  & + & { border-top: 1px solid $rule; }
  img { width: 62px; height: 34px; object-fit: contain; flex: none; }
  &.unknown { img { filter: brightness(0) invert(1) opacity(0.22); } .ph-t { color: $dim; font-weight: 400; } }
  &.tap { cursor: pointer; &:hover { background: #26292e; } }
  &.goal { align-items: flex-start; }
  &.done { .ph-t, .ph-v { color: $dim; font-weight: 400; } } }
.ph-v { flex: none; max-width: 60%; font-weight: 600; text-align: right; color: rgba(255, 255, 255, 0.8); }
.ph-mini { flex: none; padding: 7px 14px; border-radius: 14px; font-size: 14px; font-weight: 600; background: rgba(255, 255, 255, 0.12);
  &:hover { background: $orange; }
  &.off { background: none; color: $dim; padding: 7px 2px; &:hover { color: #fff; background: none; } } }
.ph-go { width: 9px; height: 15px; path { fill: none; stroke: $dim; stroke-width: 2.6; stroke-linecap: round; stroke-linejoin: round; } }
.ph-share { flex: none; width: 62px; height: 6px; border-radius: 3px; background: rgba(255, 255, 255, 0.1); overflow: hidden;
  i { display: block; height: 100%; border-radius: 3px; background: var(--bng-orange-b400); } }
.ph-now { margin: 4px 6px 16px; b { display: block; font: 800 58px/1.02 $head; } span { font-size: 17px; color: rgba(255, 255, 255, 0.75); } }
.ph-day { display: block; width: 100%; margin-bottom: 8px; text { fill: $dim; font-size: 12px; text-anchor: middle; }
  .nw { stroke: rgba(255, 255, 255, 0.3); stroke-dasharray: 3 3; } .dt { fill: #fff; } }

/* the events */
.ph-hero.ev { width: 100%; box-sizing: border-box; background: linear-gradient(135deg, #6a45c9, #3a2a78); }
.ph-far { flex: none; font-size: 15px; font-weight: 600; text-align: right; small { font-weight: 400; } &.on { color: var(--bng-orange-b400); } }
.ph-ev { > img { display: block; width: 100%; height: 132px; object-fit: contain; } h1 { margin: 4px 4px 2px; font-size: 30px; } > p { margin: 0 4px 12px; }
  .ph-btn { margin: 0 0 8px; } }
.ph-chips { display: flex; gap: 8px; margin: 0 2px 14px; }
.ph-say { font-size: 16.5px; line-height: 1.4; }
.ph-stats.two { grid-template-columns: 1fr 1fr; }
.ph-li.score { min-height: 24px; padding: 8px 16px; > b { width: 22px; color: $dim; font-weight: 600; } &.me { background: rgba(255, 102, 0, 0.22); > b { color: #fff; } } .ph-t { font-weight: 500; } }
.ph-card.real { font-size: 15px; line-height: 1.42; .ph-lab { margin: 0 0 4px; } small { margin-top: 8px; } }

/* the species */
.ph-dex { display: grid; grid-template-columns: 1fr 1fr; gap: 10px;
  button { display: flex; flex-direction: column; padding: 12px 14px; border-radius: 20px; background: $card; min-width: 0;
    &:hover { background: #26292e; }
    &.gold { background: linear-gradient(150deg, #4a3c14, #1d1f23 70%); }
    img { width: 100%; height: 66px; object-fit: contain; margin-bottom: 6px; } b { font-size: 15px; font-weight: 600; line-height: 1.2; }
    &.unknown { img { filter: brightness(0) invert(1) opacity(0.16); } b { color: $dim; font-weight: 400; } } } }
.ph-one { text-align: center; > img { width: 100%; height: 170px; object-fit: contain; } h1 { margin: 6px 0 0; }
  .ph-list { margin-top: 20px; text-align: left; } &.unknown > img { filter: brightness(0) invert(1) opacity(0.16); } }

/* goals, settings */
.ph-stats { display: grid; grid-template-columns: repeat(3, 1fr); padding: 14px 0; margin-bottom: 12px; border-radius: 20px; background: $card; text-align: center; font-size: 13.5px; color: $dim;
  b { display: block; font: 800 24px/1.2 $head; color: #fff; } }
.ph-tick { flex: none; width: 22px; height: 22px; margin-top: 1px; box-sizing: border-box; border-radius: 50%; border: 2px solid rgba(255, 255, 255, 0.28);
  svg { display: block; } path { fill: none; stroke: #0c0d0f; stroke-width: 2.4; stroke-linecap: round; stroke-linejoin: round; } }
.done .ph-tick { background: $green; border-color: $green; }
.ph-meter { display: block; height: 5px; margin-top: 8px; border-radius: 3px; background: rgba(255, 255, 255, 0.12); overflow: hidden;
  i { display: block; height: 100%; border-radius: 3px; background: var(--bng-orange-b400); } }
.ph-seg { display: flex; padding: 4px; border-radius: 16px; background: $card;
  button { flex: 1; padding: 10px 0; border-radius: 12px; text-align: center; font-weight: 600; color: $dim; &:hover { color: #fff; } &.on { background: $orange; color: #fff; } } }
.ph-switch { position: relative; flex: none; width: 50px; height: 30px; border-radius: 15px; background: #44484f; transition: background 0.15s;
  i { position: absolute; left: 3px; top: 3px; width: 24px; height: 24px; border-radius: 50%; background: #fff; transition: left 0.15s; }
  &.on { background: $orange; i { left: 23px; } } }
.ph-binds { flex: none; display: flex; gap: 4px; }

.ph-toast { position: absolute; z-index: 5; left: 16px; right: 16px; top: 54px; padding: 14px 18px; border-radius: 20px; background: #2c2f35; font-size: 15px; font-weight: 500; box-shadow: 0 10px 30px rgba(0, 0, 0, 0.5); }
.ph-bar { position: absolute; z-index: 4; left: 0; right: 0; bottom: 0; height: 30px; background: linear-gradient(transparent, rgba(12, 13, 15, 0.85)); display: flex; align-items: center; justify-content: center;
  i { width: 136px; height: 5px; border-radius: 3px; background: rgba(255, 255, 255, 0.75); } &:hover i { background: #fff; } }
</style>
