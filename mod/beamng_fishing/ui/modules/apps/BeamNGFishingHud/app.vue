<!-- The fishing HUD: the hotbar (rods, baits, the cooler) with the money and the keys; above it what to do now, the catch
just landed, a goal reached, the boat's sounder; at its left end the angler's scale: the line's tension on its dial, the
fish on its hook with the strength it has left; and, at the screen's centre, the crosshair with the item looked at or
carried and what the keys do with it. The game's own look, from its own
parts: the crosshair and its card are the vehicle triggers' (VehicleTriggerCrosshair.vue), the catch and the goals its
toasts (ToastItem.vue), the keys its BngBinding (whatever they're bound to), the colours its --bng-* ones.
Data: 'BeamNGFishingHud' from lua/ge/extensions/beamngFishing/core.lua. -->
<template>
  <div class="fh" v-if="s && (s.walking || s.gauges || s.panel || s.asleep) && !s.menuOpen">
    <!-- (asleep in the tent: dark, and light again; at the road's beginning the self-test, while the world is made) -->
    <Teleport to="body"><Transition name="bf-night"><div v-if="s.asleep" class="bf-night"><div v-if="list(s.night).length" class="bf-boot"><div v-for="(l, i) in list(s.night)" :key="i"><span>{{ l.what }}</span><i></i><b>{{ l.says }}</b></div></div></div></Transition></Teleport>
    <!-- (trip mode, trip/robot.lua: you're a machine. Nearly out of charge, your sight flickers; out, it goes dark, and the self-test
         scrolls by as you come to) -->
    <Teleport to="body">
      <div v-if="s.robot && s.robot.flicker && !s.robot.dark" class="bf-flicker" :style="{ '--k': s.robot.flicker }"><i></i></div>
      <div v-if="s.robot && s.robot.storm" class="bf-storm" :style="{ opacity: 0.25 + 0.75 * s.robot.storm }"></div>
      <Transition name="bf-out"><div v-if="s.robot && s.robot.dark" class="bf-out"><div class="bf-crt"></div>
        <div class="bf-boot"><div v-for="(l, i) in list(s.robot.lines)" :key="i"><span>{{ l.what }}</span><i></i><b>{{ l.says }}</b></div></div></div></Transition>
    </Teleport>
    <!-- (the app's box is the bottom strip and clips what is outside it: the crosshair goes over the whole screen) -->
    <Teleport to="body">
      <div class="bf-aim" v-if="aimShown">
        <div class="dot" :class="{ on: !!target }"></div>
        <!-- the item, under the crosshair: its name, grade and weight; then a row a key, the lesser ones dimmer -->
        <div class="aim-pill" v-if="target && !s.tool">
          <div class="aim-head">
            <span class="aim-name">{{ target.name }}</span><span v-if="target.level != null" class="bf-wear"><i :style="wear(target.level)"></i></span>
            <span v-if="target.grade" class="grade" :class="'g-' + target.grade.toLowerCase()">{{ target.grade }}</span>
            <span class="aim-sub" v-if="target.detail">{{ target.detail }}</span>
            <span v-if="target.dots" class="bf-nuts"><i v-for="n in target.dots.of" :key="n" :class="{ on: n <= target.dots.n }"></i></span>
          </div>
          <div v-if="target.wanted" class="aim-want">{{ target.wanted }}</div>
          <div v-for="(k, i) in keys" :key="i" class="aim-row" :class="{ extra: k.extra, tip: !k.key }">
            <span v-if="k.key" class="aim-key"><BngBinding :action="k.act || ACTIONS[k.key]" show-unassigned /></span>{{ k.text }}
          </div>
        </div>
      </div>
      <!-- the angler's scale, hung at the hotbar's left end (small and out of the way, as Fishing Planet's and The Angler's
           gauges; but a thing from a tackle box): a brass dial with the line's tension, the metres of line out on its
           counter, a mark where the drag gives; the fish on its hook is the fish on yours: as full as it is strong,
           wriggling while it fights. The swing and the bite use it too. -->
      <div class="bf-scale" v-if="dial" :class="dial.tone" :style="{ left: scaleLeft + 'px' }">
        <svg viewBox="0 0 220 330" class="sc-svg">
          <defs>
            <linearGradient id="bfBrass" x1="0" y1="0" x2="1" y2="1">
              <stop offset="0" stop-color="#f1dca0" /><stop offset=".28" stop-color="#b48c46" /><stop offset=".55" stop-color="#6d4f22" />
              <stop offset=".78" stop-color="#c9a259" /><stop offset="1" stop-color="#7d5d2b" />
            </linearGradient>
            <linearGradient id="bfBrass2" x1="1" y1="1" x2="0" y2="0"><stop offset="0" stop-color="#d9b76c" /><stop offset=".5" stop-color="#5b411b" /><stop offset="1" stop-color="#a98242" /></linearGradient>
            <radialGradient id="bfFace" cx=".45" cy=".35" r=".8"><stop offset="0" stop-color="#f3ebd4" /><stop offset=".7" stop-color="#dccfae" /><stop offset="1" stop-color="#a8976f" /></radialGradient>
            <linearGradient id="bfGlass" x1="0" y1="0" x2=".35" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".55" /><stop offset=".5" stop-color="#fff" stop-opacity=".05" /><stop offset="1" stop-color="#fff" stop-opacity="0" /></linearGradient>
            <linearGradient id="bfRoll" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#14110c" /><stop offset=".5" stop-color="#3a3428" /><stop offset="1" stop-color="#14110c" /></linearGradient>
            <clipPath id="bfFish"><path :d="FISH" /></clipPath>
          </defs>
          <!-- the ring it hangs by, the body, the face -->
          <path d="M110 22 V8" class="sc-stem" /><circle cx="110" cy="10" r="9" class="sc-ring" />
          <circle cx="110" cy="112" r="98" fill="url(#bfBrass)" class="sc-body" />
          <circle cx="110" cy="112" r="90" fill="url(#bfBrass2)" />
          <circle cx="110" cy="112" r="85" fill="url(#bfFace)" />
          <circle v-for="k in 4" :key="'v' + k" :cx="110 + 94 * Math.cos(Math.PI * (k / 2 - 0.25))" :cy="112 + 94 * Math.sin(Math.PI * (k / 2 - 0.25))" r="2.6" class="sc-screw" />
          <template v-if="dial.zones">
            <path :d="arc(72, 0.7, 0.85)" class="sc-zone warn" /><path :d="arc(72, 0.85, 1)" class="sc-zone hot" />
          </template>
          <line v-for="t in TICKS" :key="t.v" v-bind="tick(t)" class="sc-tick" :class="{ major: t.major }" />
          <text v-for="n in 6" :key="'n' + n" v-bind="numeral((n - 1) / 5)" class="sc-num" :class="{ hot: dial.zones && n === 6 }">{{ (n - 1) * 2 }}</text>
          <text x="110" y="88" class="sc-cap">{{ dial.cap }}</text>
          <!-- the metres out, on a line counter's wheels -->
          <g v-if="dial.count != null">
            <g v-for="(d, k) in digits" :key="'d' + k">
              <rect :x="71 + k * 22" y="136" width="20" height="27" rx="2.5" fill="url(#bfRoll)" class="sc-wheel" />
              <text :x="81 + k * 22" y="156.5" class="sc-digit">{{ d }}</text>
            </g>
            <text x="141" y="156" class="sc-unit">m</text>
          </g>
          <text v-else-if="dial.big" x="110" y="158" class="sc-big">{{ dial.big }}</text>
          <!-- where the drag gives: a notch on the rim -->
          <path v-if="dial.drag != null" :d="notch(dial.drag)" class="sc-drag" :class="{ tight: dial.dragTight, slip: dial.slip }" />
          <g class="sc-needle" :style="{ transform: 'rotate(' + (150 + 240 * dial.value) + 'deg)' }">
            <path d="M92 109.2 L176 111.1 L176 112.9 L92 114.8 Z" /><circle cx="94" cy="112" r="6" />
          </g>
          <circle cx="110" cy="112" r="9.5" fill="url(#bfBrass)" class="sc-hub" />
          <path d="M35 82 A80 80 0 0 1 176 68 A130 130 0 0 1 35 82 Z" fill="url(#bfGlass)" />
          <path v-if="dial.crack" d="M150 60 L139 84 L156 101 L143 124 M139 84 L118 76 M156 101 L181 104 M143 124 L158 141 M139 84 L146 62 L166 74" class="sc-crack" />
          <!-- the hook, and the fish on it -->
          <g v-if="dial.fish != null">
            <path d="M110 210 V228 a9 9 0 1 0 9 9" class="sc-hook" />
            <g class="sc-fish" :class="{ alive: dial.fish > 0.03, wild: dial.wild }">
              <path :d="FISH" class="sc-fish-back" />
              <rect clip-path="url(#bfFish)" x="78" :y="322 - 86 * dial.fish" width="64" :height="86 * dial.fish + 2" class="sc-fish-fill" :class="{ low: dial.fish < 0.25 }" />
              <path :d="FISH" class="sc-fish-line" /><circle cx="105.5" cy="248" r="2" class="sc-eye" />
            </g>
          </g>
        </svg>
      </div>
    </Teleport>

    <div class="stage" v-if="s.phase !== 'off'">
      <!-- the catch -->
      <div v-if="s.phase === 'landing' && s.catch" class="toast" :class="'a-' + (s.catch.gold ? 'gold' : s.catch.tier)">
        <img :src="icon('fish_' + s.catch.id + (s.catch.gold ? '_gold' : ''))" />
        <div class="toast-body">
          <span class="tag">{{ tierName(s.catch) }}</span>
          <div class="toast-name">{{ s.catch.name }}</div>
          <div class="toast-sub">
            {{ s.catch.weight }}
            <span v-if="s.catch.new" class="good"> · new species</span>
            <span v-else-if="s.catch.best" class="good"> · personal best</span>
            <span v-if="s.catch.trophy" class="good"> · trophy</span>
          </div>
        </div>
        <div class="toast-price">${{ s.catch.value }}</div>
      </div>

      <!-- a bite, a fight, a swing: what to do, big, with the mouse as it should be (its button lit: hold it) -->
      <div v-else-if="call" class="call" :class="call.tone">
        <i class="turn" v-if="dial && dial.turn === 'left'" :class="{ on: dial.lever }"><svg viewBox="0 0 26 20"><path d="M10 2 L2 10 L10 18 M20 2 L12 10 L20 18" /></svg></i>
        <svg v-if="call.mouse" viewBox="0 0 20 28" class="mouse" :class="call.mouse"><rect x="1.5" y="1.5" width="17" height="25" rx="8.5" /><path d="M10 1.5 V12 H1.5 V10 A8.5 8.5 0 0 1 10 1.5 Z" class="btn" /></svg>
        <b>{{ call.text }}</b><span v-if="call.sub" class="dim">{{ call.sub }}</span>
        <i class="turn" v-if="dial && dial.turn === 'right'" :class="{ on: dial.lever }"><svg viewBox="0 0 26 20"><path d="M16 2 L24 10 L16 18 M6 2 L14 10 L6 18" /></svg></i>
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
      <div class="toast-name">{{ s.goal.title }}</div><div v-if="s.goal.sub" class="toast-sub">{{ s.goal.sub }}</div></div><div v-if="s.goal.pay" class="toast-price">+${{ s.goal.pay }}</div>
      <span v-if="s.goal.act" class="key toast-key"><BngBinding :action="s.goal.act" show-unassigned />{{ s.goal.keyText }}</span></div>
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

    <!-- a tool in hand (the debender): its card down here, not over the metal you work on: what it's at, how much of the
         bend is out, the keys in one row -->
    <div v-if="s.tool && target" class="bt-strip" :class="{ solid: s.tool.can }">
      <!-- a jerry can, a tyre pump: what's in it, how much (its gauge: a mark at the right pressure); at a car, a pond, a pump which way it goes, as an arrow between the two -->
      <div v-if="s.tool.can" class="cn">
        <div class="cn-side">
          <span class="lq" :class="'lq-' + (s.tool.can.liquid || 'none')"><svg viewBox="0 0 24 24"><path :d="LIQUID[s.tool.can.liquid || 'can']" /></svg></span>
          <div class="cn-text"><b>{{ target.name }}</b><span class="dim">{{ s.tool.can.name }}{{ s.tool.can.tips ? ' · pouring out' : '' }}</span></div>
          <template v-if="s.tool.can.level != null"><span class="cn-bar"><i :class="'lq-' + (s.tool.can.liquid || 'none')" :style="{ width: pc(s.tool.can.level) }"></i><s v-if="s.tool.can.mark" :style="{ left: pc(s.tool.can.mark) }"></s></span><span class="cn-l">{{ s.tool.can.words }}</span></template>
        </div>
        <template v-if="flow">
          <svg class="cn-way" :class="[flow.way, { off: !flow.ok, busy: flow.busy }]" viewBox="0 0 64 28"><path d="M3 9.500H40V2L61 14 40 26V18.500H3Z" /></svg>
          <div class="cn-side" :class="{ off: !flow.ok }">
            <span class="lq" :class="'lq-' + flow.liquid"><svg viewBox="0 0 24 24"><path :d="LIQUID[flow.liquid]" /></svg></span>
            <div class="cn-text"><b>{{ flow.name }}</b><span class="dim">{{ flow.of || (flow.way === 'in' ? '' : 'unlimited') }}</span></div>
          </div>
        </template>
      </div>
      <div v-if="flow && flow.why" class="cn-why">{{ flow.why }}</div>
      <div v-if="!s.tool.can" class="bt-head">
        <b>{{ target.name }}</b><span v-if="target.level != null" class="bf-wear"><i :style="wear(target.level)"></i></span><span v-if="target.detail" class="dim">{{ target.detail }}</span><span v-if="target.dots" class="bf-nuts"><i v-for="n in target.dots.of" :key="n" :class="{ on: n <= target.dots.n }"></i></span><span v-if="target.wanted" class="aim-want">{{ target.wanted }}</span>
        <b v-if="s.tool.hot" class="bt-hot">{{ s.tool.hot }}</b>
        <span v-if="s.tool.out != null" class="bt-track"><i :style="{ width: Math.round(100 * s.tool.out) + '%' }" :class="{ done: s.tool.out >= 1 }"></i></span>
      </div>
      <div class="bt-keys">
        <span v-for="(k, i) in keys" :key="i" class="key" :class="{ less: k.extra }"><BngBinding v-if="k.key || k.act" :action="k.act || ACTIONS[k.key]" show-unassigned />{{ k.text }}</span>
      </div>
    </div>

    <!-- under a bonnet: a row for each liquid, the battery, the engine: how much of it, what comes in or goes now, and what to do about what's low -->
    <Teleport to="body"><div v-if="s.panel && s.panel.car" class="fl">
      <div class="fl-title">{{ s.panel.title }}</div>
      <div v-for="r in list(s.panel.rows)" :key="r.id" class="fl-row" :class="[r.tone, { sel: r.sel }]">
        <span class="lq" :class="'lq-' + r.icon"><svg viewBox="0 0 24 24"><path :d="LIQUID[r.icon]" /></svg></span>
        <span v-if="r.way" class="fl-way" :class="[r.way, { off: r.idle }]"><svg viewBox="0 0 64 28"><path d="M3 9.500H40V2L61 14 40 26V18.500H3Z" /></svg></span>
        <span class="fl-name">{{ r.name }}</span>
        <span class="fl-much">{{ r.detail }}</span>
        <span v-if="r.value != null" class="fl-bar"><i :class="'lq-' + r.icon" :style="{ width: pc(r.value) }"></i>
          <i v-if="r.from != null" class="fl-new" :class="r.way" :style="{ left: pc(Math.min(r.from, r.value)), width: pc(Math.abs(r.value - r.from)) }"></i><s v-if="r.mark" :style="{ left: pc(r.mark) }"></s></span>
        <span v-if="r.say" class="fl-say">{{ r.say }}</span>
      </div>
    </div></Teleport>

    <!-- trip mode (trip/mode.lua's hud): small bars, on foot and in a car; a list of what is looked into (under a bonnet) at the right -->
    <div v-if="bars.length || (!s.walking && chips.length)" class="tg-strip">
      <template v-if="!s.walking">
      <svg v-if="seek" class="seek" :class="{ quiet: seek.quiet, here: seek.here }" viewBox="-13 -13 26 26">
        <circle r="11.500" class="sk-rim" /><circle r="6" class="sk-in" />
        <g class="sk-way" :style="{ transform: `rotate(${seek.turn}deg)` }"><path :d="wedge(seek.half)" class="sk-wedge" :style="{ opacity: 0.3 + 0.55 * seek.near }" /></g>
        <path d="M0 0V-11.500" class="sk-sweep" /><circle r="1.500" class="sk-you" />
      </svg>
        <span v-for="g in chips" :key="g.id" class="chip" :class="[g.tone, { on: g.on }]" :title="g.label">
          <svg viewBox="0 0 24 24"><path :d="CHIPS[g.icon].line" class="c-line" /><g :clip-path="'url(#tgc-' + g.icon + ')'"><rect x="0" :y="chipTop(g)" width="24" height="24" class="c-fill" /></g><path v-if="g.on" d="M13.300 7.500 9.300 13.200h2.500l-1.100 4.300 4.200-5.900h-2.600Z" class="c-bolt" /></svg>{{ g.text }}
          <span v-if="g.key" class="key less"><BngBinding :action="g.key" show-unassigned />{{ g.keyText }}</span>
        </span>
        <span v-if="s.standby" class="standby">standby</span>
      </template>
      <span v-for="g in bars" :key="g.id" class="tg" :class="g.tone">
        <span class="tg-name">{{ g.label }}</span><span class="tg-track"><i :style="{ width: Math.round(100 * Math.max(0, Math.min(1, g.value))) + '%' }"></i></span>
        <span v-if="g.text" class="tg-text">{{ g.text }}</span>
      </span>
    </div>
    <!-- stuck, or the world put something in your way (trip/wayout.lua): what it is, and the key that's the way out -->
    <Teleport to="body"><div v-if="s.way" class="tg-way" :class="{ world: s.way.world }">
      <b>{{ s.way.text }}</b><span v-if="s.way.sub">{{ s.way.sub }}</span>
      <span class="key"><BngBinding :action="s.way.key" show-unassigned />{{ s.way.keyText }}</span>
      <i v-if="s.way.left != null" :style="{ width: Math.round(100 * s.way.left) + '%' }"></i>
    </div></Teleport>
    <Teleport to="body"><div v-if="s.build" class="tg-build">{{ s.build }}</div></Teleport>
    <Teleport to="body"><div v-if="s.panel && !s.panel.car" class="tg-panel">
      <div class="tg-title">{{ s.panel.title }}</div>
      <div v-for="(r, i) in list(s.panel.rows)" :key="i" class="tg-row" :class="[r.tone, { sel: r.sel }]">
        <span class="tg-what">{{ r.name }}</span><span class="tg-detail">{{ r.detail }}</span>
        <span v-if="r.value != null" class="tg-track"><i :style="{ width: Math.round(100 * Math.max(0, Math.min(1, r.value))) + '%' }"></i></span>
      </div>
    </div></Teleport>

    <div class="bar" ref="barEl" v-if="s.walking">
      <div class="money">${{ s.money }}</div>
      <div class="slots">
        <div v-for="(it, k) in s.slots" :key="k" class="slot" :class="[slotClass(it), { open: s.carrying && it.empty }]">
          <template v-if="!it.empty">
            <img v-if="it.id !== 'none'" :src="icon(it.icon || 'bait_' + it.id)" />
            <span v-else class="bare">∅</span>
            <u v-if="it.can" class="full"><s :class="'lq-' + (it.can.liquid || 'none')" :style="{ width: pc(it.can.level) }"></s></u>
            <b v-if="it.kind !== 'rod' && it.count >= 0 && !it.durable">{{ it.count }}</b>
          </template>
          <i>{{ k + 1 }}</i>
        </div>
      </div>
      <div class="cooler" :class="{ full: s.cooler >= s.capacity }">
        <img :src="icon('cooler')" /><span>{{ s.cooler }}<span class="dim">/{{ s.capacity }} kg</span></span>
      </div>
      <!-- what the camp does for you: warm by the fire, fed, rested, and the minutes left of it -->
      <div v-if="comfort.length" class="comfort">
        <span v-for="c in comfort" :key="c.id" :class="c.id"><svg viewBox="0 0 24 24"><path :d="COMFORT[c.id]" /></svg>{{ c.min }}</span>
      </div>
    </div>
    <!-- what you run on, in a trip: your battery; your joints' oil and rust when there's something to say of them (beside the keys: in the
         bar they would make it wider than the app) -->
    <div class="below" v-if="s.walking">
    <div v-if="chips.length" class="vitals">
      <!-- a part you look for is near (trip/sense.lua): roughly which way, as a sector that narrows as you come closer. No arrow, no distance -->
      <svg v-if="seek" class="seek" :class="{ quiet: seek.quiet, here: seek.here }" viewBox="-13 -13 26 26">
        <circle r="11.500" class="sk-rim" /><circle r="6" class="sk-in" />
        <g class="sk-way" :style="{ transform: `rotate(${seek.turn}deg)` }"><path :d="wedge(seek.half)" class="sk-wedge" :style="{ opacity: 0.3 + 0.55 * seek.near }" /></g>
        <path d="M0 0V-11.500" class="sk-sweep" /><circle r="1.500" class="sk-you" />
      </svg>
      <span v-for="g in chips" :key="g.id" class="chip" :class="[g.tone, { on: g.on }]">
        <svg viewBox="0 0 24 24"><path :d="CHIPS[g.icon].line" class="c-line" /><g :clip-path="'url(#tgc-' + g.icon + ')'"><rect x="0" :y="chipTop(g)" width="24" height="24" class="c-fill" /></g><path v-if="g.on" d="M13.300 7.500 9.300 13.200h2.500l-1.100 4.300 4.200-5.900h-2.600Z" class="c-bolt" /></svg>{{ g.text }}
        <span v-if="g.key" class="key less"><BngBinding :action="g.key" show-unassigned />{{ g.keyText }}</span>
      </span>
      <span v-if="s.standby" class="standby">standby</span>
    </div>
    <div class="under">
      <template v-if="s.rest">
        <span class="dim">{{ s.rest.rod }} on the bank stick<template v-if="s.rest.dist != null"> · {{ s.rest.dist }} m</template></span>
        <span class="key"><BngBinding action="beamngFishing_grab" />take rod<template v-if="s.rest.bell === 'ringing'"> · strike!</template></span>
      </template>
      <template v-else>
        <span v-if="s.phase !== 'off' && !s.hanging" class="dim">{{ s.rodName }} · {{ s.reelName }} · {{ s.baitName }}</span>
        <span v-for="(k, i) in lineKeys" :key="i" class="key"><BngBinding :action="k.a" show-unassigned />{{ k.t }}</span>
      </template>
    </div>
    </div>
    <svg width="0" height="0" class="tg-clips"><defs><clipPath v-for="(c, k) in CHIPS" :key="k" :id="'tgc-' + k"><path :d="c.fill" /></clipPath></defs></svg>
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
// a slot: empty (nothing, or what you don't have now), what's in your hands (a light frame), the bait on the hook (an amber line)
function slotClass(it) {
  if (it.held) return "held"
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
const ACTIONS = { LMB: F + "grab", RMB: F + "throw", MW: F + "reach", E: F + "take", Z: F + "away", R: F + "rotate", F: "toggleWalkingMode" }
// a flame, a fish on a plate, a moon
const COMFORT = {
  warm: "M12 2C13 6 18 8.5 18 14a6 6 0 0 1-12 0c0-2.4 1.1-4 2.3-5.3.2 1.6.9 2.5 1.8 2.9C9.800 8 10.500 4.500 12 2Z",
  fed: "M3 12c3.200-4.600 9-5.200 13.500-1.300L21 7.500v9l-4.500-3.200C12 17.200 6.200 16.600 3 12Zm4.200-.6a1 1 0 1 0 0-.1Z",
  rested: "M20 14.500A8.500 8.500 0 1 1 9.500 4 7 7 0 0 0 20 14.500Z",
}
// trip mode's gauges: those with a picture are chips beside the comforts (a battery, a drop of oil, a rusty nut), filled as far as
// they are; the rest small bars. line: the outline, fill: what is filled, from (y) bottom to top
const CHIPS = {
  charge: { line: "M9.500 2.500h5v2h2.200a1.600 1.600 0 0 1 1.600 1.600v13.800a1.600 1.600 0 0 1-1.600 1.600H7.300a1.600 1.600 0 0 1-1.600-1.600V6.100a1.600 1.600 0 0 1 1.600-1.600h2.200Z", fill: "M7.400 6.200h9.200v13.600H7.400Z", bottom: 19.8, top: 6.2 },
  oil: { line: "M12 2.500c3.600 4.900 6.300 8.200 6.300 12a6.300 6.300 0 0 1-12.600 0c0-3.800 2.700-7.100 6.300-12Z", fill: "M12 5.300c2.800 3.900 4.700 6.400 4.700 9.200a4.700 4.700 0 0 1-9.400 0c0-2.800 1.900-5.300 4.700-9.200Z", bottom: 19.2, top: 5.3 },
  rust: { line: "M7.300 3.800h9.400L21.400 12l-4.700 8.200H7.300L2.600 12Z M12 8.600a3.400 3.400 0 1 0 0 6.800 3.400 3.400 0 0 0 0-6.800Z", fill: "M8.200 5.400h7.600l3.800 6.600-3.800 6.600H8.200L4.400 12Z", bottom: 18.6, top: 5.4 },
}
// what runs in a car and in a can: a picture and a colour for each (TackleBox.vue's FILL), the same wherever one is shown
const LIQUID = {
  fuel: "M4 21V4.500A1.500 1.500 0 0 1 5.500 3h7A1.500 1.500 0 0 1 14 4.500V12h1.200A2.300 2.300 0 0 1 17.500 14.300V17a.9.9 0 0 0 1.800 0V10.500L16.500 7.700 17.800 6.400 21.100 9.700V17a2.700 2.700 0 0 1-5.400 0V14.300a.5.5 0 0 0-.5-.5H14V21ZM6 5.200V9.500h6V5.200Z",
  oil: "M1.500 9.500 3 8l3.500 2.200H8V8H6.500V6h6v2H11v2.200h5l4.800-2.700 1.700.9L16.800 18H6v-3.200L1.500 11.800ZM4 11.600 6 12.900V11.500ZM21.500 13c1 1.500 1.500 2.300 1.500 3.200a1.500 1.500 0 0 1-3 0c0-.9.5-1.700 1.500-3.200Z",
  coolant: "M9.500 3.500a2.500 2.500 0 0 1 5 0V5H18v1.800h-3.500V8.500H17v1.800h-2.500v3a4 4 0 1 1-5 0ZM2 18.500c1.700 0 1.700 1.300 3.400 1.300v1.800C3 21.600 3 20.300 2 20.300ZM22 18.500c-1.700 0-1.700 1.300-3.400 1.300v1.800c2.400 0 2.400-1.300 3.400-1.300Z",
  water: "M12 2.500c4 5.300 6.800 8.700 6.800 12.300a6.800 6.800 0 0 1-13.600 0C5.200 11.200 8 7.800 12 2.500ZM8 14.500a4 4 0 0 0 4 4.200v-1.700a2.400 2.400 0 0 1-2.400-2.500Z",
  battery: "M5 5.500h4V7.500h6V5.500h4V7.500h1.500A1.500 1.500 0 0 1 22 9v9a1.500 1.500 0 0 1-1.500 1.500h-17A1.500 1.500 0 0 1 2 18V9A1.500 1.500 0 0 1 3.500 7.500H5ZM5 12.200v1.800h5v-1.800ZM15.600 10.600v1.600H14v1.800h1.600v1.600h1.800v-1.600H19v-1.800h-1.600v-1.600Z",
  engine: "M8 4.500h7v2h-2.500v2h3L18 11h1.500V9.500H22v8h-2.500V16H18l-2 3.500H9.500L7 17H5v-2.500H3.500V17H1.500V9.500h2V12H5V9.500h2.500l1-1H10v-2H8Z",
  pan: "M3 6h18v5h-2.500L16.500 16H12L9.500 13.500H3ZM12 17.500c1 1.400 1.500 2.200 1.500 3a1.500 1.500 0 0 1-3 0c0-.8.5-1.600 1.500-3Z",
  radiator: "M3 4h18v16H3ZM5.500 6.500v11H7v-11ZM9 6.500v11h1.500v-11ZM13 6.500v11h1.500v-11ZM17 6.500v11h1.500v-11Z",
  tyre: "M12 1.500a10.500 10.500 0 1 0 0 21 10.500 10.500 0 0 0 0-21ZM12 6.500a5.500 5.500 0 1 1 0 11 5.500 5.500 0 0 1 0-11ZM12 8.300a3.700 3.700 0 1 0 0 7.400 3.700 3.700 0 0 0 0-7.400ZM12 10.500a1.500 1.500 0 1 1 0 3 1.500 1.500 0 0 1 0-3Z",
  pump: "M2 19h20v2.500H2ZM4 17 5.500 8.500 18.500 3.500 19.500 5.800 8 10.400 7 17ZM10.500 11.500 14 10 16.500 17H12.500ZM19 9a3 3 0 1 1 0 6 3 3 0 0 1 0-6ZM19 10.500a1.500 1.500 0 1 0 0 3 1.500 1.500 0 0 0 0-3Z",
  can: "M7 3h5v2.500h4L19 9v11a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1V8l2-2.500ZM8.500 11 11 14l-2.500 3h1.900l1.600-2 1.600 2h1.900L13 14l2.500-3h-1.900L12 13l-1.600-2Z",
}
const pc = x => 100 * Math.max(0, Math.min(1, x || 0)) + "%"
// how worn a part is: a bar, from green to red, the inventory's own (TackleBox.vue's barOf)
const wear = x => ({ width: 100 * Math.max(x > 0 ? 0.04 : 0, Math.min(1, x)) + "%", background: `hsl(${Math.round(115 * Math.max(0, Math.min(1, x)))}, 60%, 48%)` })
const flow = computed(() => (s.value && s.value.tool && s.value.tool.flow) || null)
const gauges = computed(() => list(s.value && s.value.gauges))
const chips = computed(() => gauges.value.filter(g => CHIPS[g.icon]))
const bars = computed(() => gauges.value.filter(g => !CHIPS[g.icon]))
const chipTop = g => { const c = CHIPS[g.icon]; return c.bottom - (c.bottom - c.top) * Math.max(0, Math.min(1, g.value)) }
// the sense for a part you look for: its own word, some ten a second. turn: mid, unwrapped, so that it takes the short way round
const seek = ref(null)
let turn = 0
function onSense(d) {
  if (!d || d.off) { seek.value = null; return }
  turn += ((d.mid - turn) % 360 + 540) % 360 - 180
  seek.value = { ...d, turn }
}
const wedge = half => {
  if (half >= 179) return "M0-11.500a11.500 11.500 0 1 1-.01 0Z"
  const a = (half * Math.PI) / 180, x = (11.5 * Math.sin(a)).toFixed(2), y = (-11.5 * Math.cos(a)).toFixed(2)
  return `M0 0L-${x} ${y}A11.5 11.5 0 ${half > 90 ? 1 : 0} 1 ${x} ${y}Z`
}
const comfort = computed(() => list(s.value && s.value.comfort))
// the key line under the hotbar
const lineKeys = computed(() => {
  const v = s.value
  if (!v) return []
  const menus = [...(v.seated ? [{ a: F + "stand", t: "stand up" }] : []), { a: F + "menu", t: "backpack" }, { a: F + "phone", t: "phone" }, ...(v.dark ? [{ a: F + "lamp", t: v.lamp ? "lamp off" : "lamp" }] : [])]
  if (v.phase === "off") {
    return v.boat ? [{ a: F + "toggleRod", t: "rod" }, { a: "parkingbrake_toggle", t: "anchor" }, { a: F + "boatOut", t: "get out" }, ...menus]
      : [{ a: F + "toggleRod", t: "rod" }, ...menus]
  }
  if (v.hanging) return [{ a: F + "grab", t: "take off hook" }, { a: F + "cancel", t: "release" }]
  const out = [{ a: F + "use", t: actionText.value }]
  if (v.phase === "hooked") {
    if (v.drag != null) out.push({ a: F + "wheel", t: `drag ${Math.round(v.drag * 100)} %` })
    return out
  }
  const up = v.seated ? [{ a: F + "stand", t: "stand up" }] : []
  if (v.phase === "ready") return [...out, { a: F + "wheel", t: "bait" }, { a: F + "away", t: "put away" }, ...up]
  return [...out, { a: F + "cancel", t: "reel in" }, ...up]
})

const statusText = computed(() => {
  const v = s.value
  if (!v) return ""
  switch (v.phase) {
    case "ready": return v.aim === false ? "No water ahead" : ""
    case "flying": return ""
    case "waiting":
      if (v.rest) return "On the bank stick: wait for the bell"
      if (v.trolling) return "Trolling: go slowly"
      if (v.tackle === "lure") return v.retrieving ? "Reeling the lure" : v.stopGo > 0 ? "Pause..." : "Lure sinking: reel"
      if (v.tackle === "sinker") return "On the bottom: watch the rod tip"
      return "Waiting for a bite"
    case "nibble":
      if (v.rest) return "Bell: a nibble"
      return v.tackle === "sinker" ? "Nibble on the rod tip" : "Nibble"
    case "result": return v.result || ""
    default: return ""
  }
})
// the left mouse's word in the key line: a lure is worked, a float or a lead wound in
const actionText = computed(() => {
  const v = s.value
  if (!v) return ""
  if (v.phase === "hooked") return "reel"
  if (v.phase === "waiting" || v.phase === "nibble") return v.tackle === "lure" ? "reel the lure" : "reel slowly"
  return "cast"
})
// a float on a river: carried by the current, or why it stopped; the light on the water at night
const HELD = { line: "line tight", bank: "stuck at the bank", far: "end of the drift" }
const driftText = computed(() => {
  const d = s.value && s.value.drift
  if (!d) return ""
  return d.on ? `drifting ${d.speed} m/s` : HELD[d.held] || ""
})
const lightText = computed(() => {
  const by = s.value && s.value.light && s.value.light.by
  return by === "lanterns" ? "lantern" : by || "light"
})
// the scale's dial: a fraction (0 .. 1) along its 240-degree sweep (from the lower left, over the top, to the lower right)
// at radius r round its middle
const TICKS = Array.from({ length: 41 }, (_, k) => ({ v: k / 40, major: k % 8 === 0, mid: k % 4 === 0 }))
const polar = (r, t) => {
  const a = ((150 + 240 * t) * Math.PI) / 180
  return [110 + r * Math.cos(a), 112 + r * Math.sin(a)]
}
function arc(r, t0, t1) {
  const [x0, y0] = polar(r, t0), [x1, y1] = polar(r, t1)
  return `M ${x0.toFixed(2)} ${y0.toFixed(2)} A ${r} ${r} 0 ${(t1 - t0) * 240 > 180 ? 1 : 0} 1 ${x1.toFixed(2)} ${y1.toFixed(2)}`
}
function tick(t) {
  const [x1, y1] = polar(78, t.v), [x2, y2] = polar(t.major ? 65 : t.mid ? 69 : 73, t.v)
  return { x1, y1, x2, y2 }
}
function numeral(t) {
  const [x, y] = polar(53, t)
  return { x, y: y + 5.5 }
}
function notch(t) {
  const [x0, y0] = polar(80, t), [x1, y1] = polar(97, t - 0.022), [x2, y2] = polar(97, t + 0.022)
  return `M${x0.toFixed(1)} ${y0.toFixed(1)}L${x1.toFixed(1)} ${y1.toFixed(1)}L${x2.toFixed(1)} ${y2.toFixed(1)}Z`
}
// a fish hanging by its lip from the hook, its tail down (stamina fills it from the tail up)
const FISH = "M109 236 C101 241 95 253 95 268 C95 284 101 295 106 303 C101 311 95 317 91 322 C99 321 105 318 110 313 C115 318 121 321 129 322 C125 317 119 311 114 303 C119 295 125 284 125 268 C125 253 118 241 109 236 Z M95 262 C89 265 86 270 85 276 C89 275 93 273 95.5 271 Z M125 262 C131 265 134 270 135 276 C131 275 127 273 124.5 271 Z"

const dial = computed(() => {
  const v = s.value
  if (!v) return null
  if (v.phase === "hooked") {
    const t = Math.min(1, v.tension || 0)
    return {
      value: t, zones: true, cap: "LINE", tone: t > 0.85 ? "hot" : t > 0.7 ? "warn" : "", crack: t > 0.93,
      count: Math.round(v.dist || 0), fish: v.junk ? null : Math.max(0, Math.min(1, v.stamina || 0)), wild: !!v.running,
      drag: v.drag != null ? Math.min(1, v.drag) : null, dragTight: !!v.dragTight, slip: !!v.dragSlip,
      // (a run off to one side: the rod turned the other way; runSide -1 left, 1 right)
      turn: !v.junk && v.runSide ? (v.runSide > 0 ? "left" : "right") : null, lever: !!v.against && (v.angle || 0) >= 0.8,
    }
  }
  if (v.phase === "charging") return { value: v.power || 0, cap: "CAST", tone: "", big: Math.round((v.power || 0) * 100) + " %" }
  if (v.phase === "bite") return { value: v.window || 0, cap: "BITE", tone: "warn", big: "" }
  return null
})
const digits = computed(() => String(dial.value && dial.value.count != null ? dial.value.count : 0).padStart(3, "0").slice(-3))

// what to do now: { text, sub, tone, mouse: 'hold' | 'let' | 'click' }
const call = computed(() => {
  const v = s.value
  if (!v) return null
  if (v.phase === "bite") return { text: "Strike!", sub: v.rest ? "look at the rod" : "", tone: "run", mouse: "click" }
  if (v.phase === "charging") return { text: "Swing", sub: "let go to cast", tone: "", mouse: "hold" }
  if (v.phase !== "hooked") return null
  if (v.tension > 0.85) return { text: "Ease off!", sub: v.reeling ? "stop reeling" : "line about to snap", tone: "hot", mouse: "let" }
  if (v.running) return { text: "Let it run", sub: v.runSide ? (v.runSide > 0 ? "rod to the left" : "rod to the right") : "", tone: "run", mouse: "let" }
  if (v.junk) return { text: "Reel in", sub: "no fight", tone: "", mouse: "hold" }
  const x = v.stamina || 0
  return { text: x > 0.03 ? "Reel" : "Reel in", sub: v.heavy && x > 0.03 ? "too heavy for this tackle: go slowly" : "", tone: "go", mouse: "hold" }
})

// the scale hangs at the hotbar's left end, wherever that is
const barEl = ref(null)
const scaleLeft = ref(0)
function placeScale() {
  const r = barEl.value && barEl.value.getBoundingClientRect()
  if (r && r.width) scaleLeft.value = Math.round(r.left)
}

function onHud(data) {
  s.value = data
  if (data && data.phase !== "off") placeScale()
}
onMounted(() => {
  events.on("BeamNGFishingHud", onHud)
  events.on("BeamNGFishingSense", onSense)
  lua("beamngFishing_core.hudMounted(true)")
})
onUnmounted(() => {
  if (events.off) { events.off("BeamNGFishingHud", onHud); events.off("BeamNGFishingSense", onSense) }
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

/* a machine's sight, its charge nearly gone: a dip in the picture now and then, a line rolling through it (--k: 0..1, how bad) */
.bf-flicker { position: fixed; inset: 0; pointer-events: none; z-index: 2; background: #05080a; opacity: 0; animation: bf-dip calc(9s - 6s * var(--k)) linear infinite;
  i { position: absolute; left: 0; right: 0; height: 14%; top: -20%; background: linear-gradient(transparent, rgba(190, 215, 220, 0.5), transparent); animation: bf-roll 3.700s linear infinite; } }
@keyframes bf-dip { 0%, 61% { opacity: 0; } 61.500% { opacity: calc(0.20 + 0.45 * var(--k)); } 62.500% { opacity: 0.05; } 63.200% { opacity: calc(0.12 + 0.35 * var(--k)); } 64.500%, 88% { opacity: 0; }
  88.400% { opacity: calc(0.35 * var(--k)); } 89%, 100% { opacity: 0; } }
@keyframes bf-roll { from { top: -20%; } to { top: 110%; } }
/* a solar storm, or a place that's bad for electronics: a grain over everything, a cold light at the edges */
.bf-storm { position: fixed; inset: 0; pointer-events: none; z-index: 1; animation: bf-grain 0.23s steps(3) infinite; transition: opacity 0.5s linear;
  background-image: repeating-linear-gradient(0deg, rgba(200, 235, 225, 0.07) 0 1px, transparent 1px 3px), radial-gradient(ellipse at center, transparent 45%, rgba(120, 200, 190, 0.22) 100%); }
@keyframes bf-grain { 0% { background-position: 0 0, 0 0; } 33% { background-position: 0 2px, 0 0; } 66% { background-position: 0 -1px, 0 0; } 100% { background-position: 0 1px, 0 0; } }
/* ... shut down: it falls in to a line, as an old screen's, and it's dark */
.bf-out { position: fixed; inset: 0; background: #020303; z-index: 5; pointer-events: none; display: flex; align-items: center; justify-content: center; }
.bf-out-enter-active { animation: bf-fall 1.500s ease-in both; } .bf-out-leave-active { animation: bf-fall 0.900s ease-out reverse both; }
@keyframes bf-fall { 0% { opacity: 0; } 12% { opacity: 0.55; } 20% { opacity: 0.15; } 45% { opacity: 0.7; } 52% { opacity: 0.35; } 100% { opacity: 1; } }
.bf-crt { position: absolute; left: 50%; top: 50%; width: 0; height: 2px; background: #dff; opacity: 0; animation: bf-line 1.300s 1.300s ease-out both; }
@keyframes bf-line { 0% { left: 10%; width: 80%; opacity: 0; } 15% { opacity: 0.9; } 70% { left: 49.500%; width: 1%; opacity: 0.9; } 100% { left: 50%; width: 0; opacity: 0; } }
.bf-boot { text-transform: uppercase; width: 32rem; font: 500 1.250rem/1.9 "Consolas", monospace; color: #b8c7bd; letter-spacing: 0.06em;
  div { display: flex; align-items: baseline; gap: 0.6rem; } i { flex: 1; border-bottom: 2px dotted rgba(184, 199, 189, 0.28); transform: translateY(-0.250rem); } b { font-weight: 700; color: #e8efe9; } }
.bf-night { position: fixed; inset: 0; background: #000; z-index: 5; pointer-events: none; display: flex; align-items: center; justify-content: center; }
.bf-night-enter-active { transition: opacity 1.1s ease-in; } .bf-night-leave-active { transition: opacity 2.2s ease-out; }
.bf-night-enter-from, .bf-night-leave-to { opacity: 0; }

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
.bf-wear { flex: none; width: 4.5rem; height: 0.4rem; border-radius: 0.2rem; background: rgba(0, 0, 0, 0.55); box-shadow: 0 0 0 1px rgba(var(--bng-off-white-rgb), 0.16); overflow: hidden; i { display: block; height: 100%; } }
/* a part's bolts, the tight ones lit (as a market's orders are, MarketApp.vue) */
.bf-nuts { display: inline-flex; gap: 0.28rem; i { width: 0.6rem; height: 0.6rem; box-sizing: border-box; border-radius: 50%; border: 0.125rem solid rgba(var(--bng-off-white-rgb), 0.45); &.on { background: $accent; border-color: $accent; } } }
.aim-row { display: flex; align-items: center; gap: 0.35rem; padding: 0.1rem 0.4rem 0.1rem 0.1rem;
  &.extra { font-size: 0.85rem; color: $muted; } &.tip { padding: 0.1rem 0.5rem 0.2rem; } }
.aim-key { min-width: 2rem; box-sizing: border-box; text-align: center; padding-right: 0.25rem; border-right: 1px solid rgba(var(--bng-off-white-rgb), 0.2); }
.grade {
  font-size: 0.75rem; font-weight: 700; padding: 0 0.4rem; border-radius: var(--bng-corners-1); color: var(--bng-off-black); background: var(--bng-cool-gray-200);
  &.g-alive, &.g-fresh { background: $green; } &.g-good { background: var(--bng-ter-yellow-200); }
  &.g-stale { background: $accent; } &.g-spoiled { background: $red; color: #fff; }
}

/* a tool's card, over the hotbar */
.bt-strip { @extend %plate; display: flex; flex-direction: column; align-items: center; gap: 0.2rem; padding: 0.3rem 0.9rem 0.35rem; margin-bottom: 0.4rem; }
.bt-head { display: flex; align-items: center; gap: 0.6rem; white-space: nowrap; }
.bt-track { display: inline-block; width: 9rem; height: 0.35rem; border-radius: 0.2rem; background: rgba(var(--bng-off-white-rgb), 0.18); overflow: hidden;
  i { display: block; height: 100%; background: $accent; transition: width 0.12s linear; &.done { background: $green; } } }
.bt-hot { color: $red; }
.bt-keys { display: flex; flex-wrap: wrap; justify-content: center; align-items: center; gap: 0.25rem 0.9rem; font-size: 0.9rem; white-space: nowrap; .less { color: $muted; font-size: 0.85rem; } }

/* the liquids' colours (TackleBox.vue's FILL): a badge with its picture, a bar */
.lq { display: inline-flex; align-items: center; justify-content: center; flex: none; width: 1.9rem; height: 1.9rem; border-radius: var(--bng-corners-1); svg { width: 1.45rem; height: 1.45rem; }
  path { fill: #14181b; fill-rule: evenodd; } }
.lq-fuel { background: #d9a53c; } .lq-oil { background: #8a5a2b; path { fill: #fff3e2; } } .lq-coolant { background: #46c871; } .lq-water { background: #9cc4de; }
.lq-battery, .lq-engine, .lq-pan, .lq-radiator, .lq-tyre, .lq-pump { background: #c3cad0; } .lq-none { background: rgba(var(--bng-off-white-rgb), 0.16); path { fill: rgba(var(--bng-off-white-rgb), 0.75); } }

/* the can in your hands: it, the arrow, what it's held to */
.bt-strip.solid { background: #15191c; padding: 0.45rem 1.1rem 0.5rem; .cn-text b { font-size: 1.05rem; } .bt-keys { margin-top: 0.15rem; } }
.cn { display: flex; align-items: center; gap: 1rem; white-space: nowrap; padding: 0.15rem 0; }
.cn-side { display: flex; align-items: center; gap: 0.6rem; &.off { opacity: 0.45; } }
.cn-text { display: flex; flex-direction: column; line-height: 1.2; .dim { font-size: 0.85rem; } }
.cn-bar { position: relative; width: 7rem; height: 0.55rem; border-radius: 0.3rem; background: rgba(var(--bng-off-white-rgb), 0.18); overflow: hidden; i { display: block; height: 100%; } }
.cn-bar s, .fl-bar s { position: absolute; top: 0; bottom: 0; width: 0.16rem; margin-left: -0.08rem; background: $accent; }      /* (the right pressure) */
.cn-l { font-weight: 700; font-variant-numeric: tabular-nums; min-width: 5.4rem; }
.cn-way { width: 4rem; height: 1.75rem; path { fill: $accent; } &.out { transform: scaleX(-1); } &.off path { fill: rgba(var(--bng-off-white-rgb), 0.28); }
  &.busy { animation: charging 0.7s ease-in-out infinite; } }
.cn-why { color: $accent; font-weight: 700; }

/* under a bonnet: a proper dark plate, to be read over snow and sky */
.fl { position: fixed; right: 2rem; top: 24%; width: 25rem; padding: 0.7rem 0.8rem 0.8rem; pointer-events: none; z-index: 1; font-family: var(--fnt-defs); color: $text; background: #15191c;
  border-radius: var(--bng-corners-2); box-shadow: 0 0.5rem 1.6rem rgb(0 0 0 / 45%); }
.fl-title { font: 800 italic 1.25rem/1.2 $head; padding: 0 0.4rem 0.45rem; }
.fl-row { position: relative; display: grid; grid-template-columns: 2.9rem 1fr auto; align-items: center; column-gap: 0.1rem; row-gap: 0.25rem; padding: 0.42rem 0.4rem; border-radius: var(--bng-corners-1);
  & + & { border-top: 1px solid rgba(var(--bng-off-white-rgb), 0.09); } .lq { grid-row: 1 / span 2; align-self: center; width: 2.2rem; height: 2.2rem; svg { width: 1.7rem; height: 1.7rem; } }
  &.sel { background: #2b3238; box-shadow: inset 0.22rem 0 0 $accent; border-top-color: transparent; }
  &.low { .fl-much, .fl-say { color: #ffbe4d; } } &.bad { .fl-much, .fl-say { color: #ff6f61; } } }
.fl-name { font-weight: 700; font-size: 1.1rem; }
.fl-way { position: absolute; left: -4.4rem; top: 50%; margin-top: -1.1rem; width: 3.4rem; height: 2.2rem; padding: 0.35rem 0.3rem; border-radius: var(--bng-corners-1); background: #15191c;
  svg { display: block; width: 100%; height: 100%; } path { fill: $accent; } &.out svg { transform: scaleX(-1); } &.off path { fill: rgba(var(--bng-off-white-rgb), 0.28); } }
.fl-much { font-weight: 700; font-size: 1.05rem; font-variant-numeric: tabular-nums; }
.fl-bar { grid-column: 2 / span 2; position: relative; height: 0.6rem; border-radius: 0.3rem; background: rgba(var(--bng-off-white-rgb), 0.14); overflow: hidden;
  i { position: absolute; left: 0; top: 0; bottom: 0; transition: width 0.15s linear; } .fl-new { background: repeating-linear-gradient(115deg, rgba(255, 255, 255, 0.85) 0 4px, rgba(255, 255, 255, 0.45) 4px 8px); } }
.fl-say { grid-column: 2 / span 2; font-size: 0.95rem; }

/* trip mode's small bars, and its list */
.tg-strip { @extend %plate; display: flex; align-items: center; gap: 1rem; padding: 0.25rem 0.8rem; margin-bottom: 0.35rem; font-size: 0.85rem; }
.tg { display: inline-flex; align-items: center; gap: 0.4rem; } .tg-name { color: $muted; } .tg-text { font-weight: 700; }
.tg-track { display: inline-block; width: 4.5rem; height: 0.35rem; border-radius: 0.2rem; background: rgba(var(--bng-off-white-rgb), 0.18); overflow: hidden;
  i { display: block; height: 100%; background: var(--bng-off-white); transition: width 0.3s linear; } }
.good .tg-track i { background: $green; } .low .tg-track i { background: $accent; } .bad .tg-track i { background: $red; } .bad .tg-text, .bad .tg-detail { color: $red; }
.tg-way { position: fixed; left: 50%; top: 16%; transform: translateX(-50%); display: flex; align-items: center; gap: 0.9rem; padding: 0.55rem 1rem; pointer-events: none; z-index: 1;
  font-family: var(--fnt-defs); color: $text; background: $panel; border-left: 3px solid $accent; border-radius: var(--bng-corners-1); white-space: nowrap; overflow: hidden;
  b { font-weight: 700; } > span:not(.key) { color: $muted; } .key { display: inline-flex; align-items: center; gap: 0.35rem; }
  > i { position: absolute; left: 0; bottom: 0; height: 2px; background: $accent; } }
.tg-panel { position: fixed; right: 2.5rem; top: 38%; width: 17rem; padding: 0.5rem 0.8rem 0.6rem; pointer-events: none; z-index: 1; font-family: var(--fnt-defs); color: $text;
  background: $panel; border-radius: var(--bng-corners-2); }
.tg-build { position: fixed; left: 50%; top: 0.4rem; transform: translateX(-50%); padding: 0.1rem 0.7rem; pointer-events: none; z-index: 1; font: 600 0.8rem var(--fnt-defs); color: $text;
  background: $panel; border-radius: var(--bng-corners-1); }
.tg-title { font-weight: 700; margin-bottom: 0.3rem; }
.tg-row { display: flex; align-items: center; gap: 0.5rem; padding: 0.15rem 0.3rem; border-radius: var(--bng-corners-1); &.sel { background: rgba(var(--bng-off-white-rgb), 0.12); } }
.tg-what { flex: 1; } .tg-detail { font-size: 0.85rem; color: $muted; }

/* the angler's scale at the hotbar's left end (teleported: over the whole screen; left: the bar's edge, set in px) */
.bf-scale {
  position: fixed; bottom: 0.5rem; width: 12.5rem; margin-left: -13rem; pointer-events: none; z-index: 1; animation: fade 0.15s ease-out;
  &.hot { animation: buzz 0.09s linear infinite; }
}
.sc-svg { display: block; width: 100%; height: auto; overflow: visible; filter: drop-shadow(0 0.35rem 0.5rem rgba(0, 0, 0, 0.6)); }
.sc-stem { stroke: #8a6a34; stroke-width: 7; }
.sc-ring { fill: none; stroke: #b48c46; stroke-width: 4.5; }
.sc-screw { fill: #4a3617; }
.sc-tick { stroke: #2b251a; stroke-width: 1.1; &.major { stroke-width: 2.6; } }
.sc-zone { fill: none; stroke-width: 9; &.warn { stroke: rgba(208, 128, 24, 0.75); } &.hot { stroke: rgba(178, 34, 24, 0.9); } }
.sc-num { font: 800 16px/1 $head; fill: #2b251a; text-anchor: middle; &.hot { fill: #a3231a; } }
.sc-cap { font: 700 9.5px/1 var(--fnt-defs); letter-spacing: 1.6px; fill: #7b6c4c; text-anchor: middle; }
.sc-wheel { stroke: #6d4f22; stroke-width: 1.2; }
.sc-digit { font: 700 19px/1 "Consolas", monospace; fill: #f6efdc; text-anchor: middle; }
.sc-unit { font: 700 13px/1 var(--fnt-defs); fill: #4a4130; }
.sc-big { font: 800 italic 21px/1 $head; fill: #2b251a; text-anchor: middle; }
.sc-drag { fill: #2f6fae; stroke: #0d1a26; stroke-width: 1; &.tight { fill: #b22218; } &.slip { animation: blink 0.2s steps(2) infinite; } }
.sc-needle { transform-origin: 110px 112px; transition: transform 0.09s linear; path, circle { fill: #a3231a; filter: drop-shadow(0 1.5px 1px rgba(0, 0, 0, 0.45)); } }
.sc-hub { stroke: #4a3617; stroke-width: 1; }
.sc-crack { fill: none; stroke: rgba(255, 255, 255, 0.9); stroke-width: 1.5; filter: drop-shadow(0 1px 0 rgba(60, 50, 30, 0.7)); }
.sc-hook { fill: none; stroke: #c9ccd0; stroke-width: 3.4; stroke-linecap: round; }
.sc-fish { transform-origin: 109px 236px; animation: sway 2.6s ease-in-out infinite;
  &.alive { animation: wriggle 0.55s ease-in-out infinite; } &.wild { animation: thrash 0.2s linear infinite; } }
.sc-fish-back { fill: rgba(24, 28, 32, 0.78); }
.sc-fish-fill { fill: #4fa3d8; transition: y 0.2s linear, height 0.2s linear; &.low { fill: #8b98a0; } }
.sc-fish-line { fill: none; stroke: #eef2f4; stroke-width: 2.2; stroke-linejoin: round; }
.sc-eye { fill: #fff; }

/* what to do now */
.call { @extend %plate; display: flex; align-items: center; gap: 0.6rem; padding: 0.3rem 1.1rem 0.35rem 0.8rem;
  b { font: 800 italic 1.7rem/1.1 $head; color: #fff; } .dim { font-size: 0.95rem; }
  &.go b { color: $green; } &.run b { color: $accent; } &.hot { box-shadow: inset 0 0 0 0.12rem $red; b { color: #ff7a6a; } animation: buzz 0.09s linear infinite; } }
.mouse { width: 1.25rem; height: 1.75rem; overflow: visible; rect { fill: rgba(0, 0, 0, 0.35); stroke: $text; stroke-width: 1.8; }
  .btn { fill: transparent; stroke: $text; stroke-width: 1.4; }
  &.hold .btn { fill: $accent; } &.click .btn { fill: $accent; animation: blink 0.18s steps(2) infinite; } }
.turn { width: 1.5rem; height: 1.15rem; svg { width: 100%; height: 100%; overflow: visible; }
  path { fill: none; stroke: $text; stroke-width: 3; animation: blink 0.5s ease-in-out infinite alternate; } &.on path { stroke: $accent; animation: none; } }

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
.toast .toast-key { background: none; border-radius: 0; padding: 0 0 0 1rem; border-left: 1px solid rgba(var(--bng-off-white-rgb), 0.2); font-size: 0.95rem; align-self: stretch; }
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
  .full { position: absolute; left: 0.25rem; right: 0.25rem; bottom: 0.2rem; height: 0.3rem; border-radius: 0.15rem; background: rgba(var(--bng-off-white-rgb), 0.28); overflow: hidden; text-decoration: none; s { display: block; height: 100%; } }
}
.cooler {
  display: flex; align-items: center; gap: 0.4rem; min-width: 4rem; font-size: 0.95rem; font-weight: 600;
  img { width: 1.8rem; height: 1.8rem; }
  &.full { color: $red; }
}
.comfort { display: flex; gap: 0.55rem; padding-left: 0.7rem; border-left: 1px solid rgba(var(--bng-off-white-rgb), 0.18); font-size: 0.9rem; font-weight: 600;
  span { display: inline-flex; align-items: center; gap: 0.2rem; } svg { width: 1.15rem; height: 1.15rem; fill: $text; }
  .warm svg { fill: $accent; } .fed svg { fill: $green; } .rested svg { fill: var(--bng-add-blue-400); } }
.chip { display: inline-flex; align-items: center; gap: 0.25rem; font-weight: 600; font-variant-numeric: tabular-nums; white-space: nowrap; .key { font-weight: 400; margin-left: 0.5rem; color: $muted; }
  svg { width: 1.25rem; height: 1.25rem; } .c-line { fill: none; stroke: rgba(var(--bng-off-white-rgb), 0.75); stroke-width: 1.500; } .c-fill { fill: var(--bng-off-white); transition: y 0.4s linear; }
  .c-bolt { fill: var(--bng-off-black); stroke: var(--bng-off-white); stroke-width: 0.700; }
  &.low { color: $accent; .c-fill { fill: $accent; } .c-line { stroke: $accent; } } &.bad { color: $red; .c-fill { fill: $red; } .c-line { stroke: $red; } }
  &.on .c-fill { fill: $green; animation: charging 1.6s ease-in-out infinite; } }
.seek { width: 2.1rem; height: 2.1rem; margin: -0.15rem 0; .sk-rim { fill: rgba(var(--bng-off-black-rgb), 0.5); stroke: rgba(var(--bng-off-white-rgb), 0.45); stroke-width: 0.800; }
  .sk-in { fill: none; stroke: rgba(var(--bng-off-white-rgb), 0.18); stroke-width: 0.600; } .sk-way { transition: transform 0.25s linear; } .sk-wedge { fill: $accent; transition: opacity 0.4s; }
  .sk-sweep { stroke: rgba(var(--bng-off-white-rgb), 0.5); stroke-width: 0.700; animation: sweep 2.4s linear infinite; } .sk-you { fill: var(--bng-off-white); }
  &.here .sk-wedge { animation: charging 1.2s ease-in-out infinite; } &.quiet { opacity: 0.7; .sk-sweep { opacity: 0.4; } } }
.aim-want { font-size: 0.85rem; font-weight: 600; color: $accent; padding: 0 0.5rem 0.15rem; }
.standby { color: $muted; font-size: 0.85rem; animation: fade 3s ease-out; }
.tg-clips { position: absolute; }
.below { display: flex; align-items: stretch; gap: 0.35rem; margin-top: 0.3rem; .under { margin-top: 0; } }
.vitals { @extend %plate; display: flex; align-items: center; gap: 0.8rem; padding: 0.2rem 0.8rem; font-size: 0.95rem; }
.under { font-size: 0.9rem; margin-top: 0.3rem; display: flex; align-items: center; gap: 1rem; padding: 0.2rem 0.9rem;
  background: $panel; border-radius: var(--bng-corners-2); }
.key { display: inline-flex; align-items: center; gap: 0.35rem; }

@keyframes fade { from { opacity: 0; } to { opacity: 1; } }
@keyframes sweep { from { transform: rotate(0deg); } to { transform: rotate(360deg); } }
@keyframes charging { 0%, 100% { opacity: 1; } 50% { opacity: 0.45; } }
@keyframes blink { from { opacity: 1; } to { opacity: 0.35; } }
@keyframes buzz { 0% { transform: translate(0.08rem, -0.06rem); } 33% { transform: translate(-0.09rem, 0.05rem); } 66% { transform: translate(0.05rem, 0.09rem); } 100% { transform: translate(-0.06rem, -0.08rem); } }
@keyframes sway { 0%, 100% { transform: rotate(-3deg); } 50% { transform: rotate(3deg); } }
@keyframes wriggle { 0%, 100% { transform: rotate(-9deg); } 50% { transform: rotate(9deg); } }
@keyframes thrash { 0%, 100% { transform: rotate(-24deg) scaleX(0.92); } 50% { transform: rotate(24deg); } }
</style>
