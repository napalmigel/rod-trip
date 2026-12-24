<!-- Rod Trip's inventory (I): your backpack on the right, what you stand at on the left (the trader, the cooler and
  the other containers, the cars, the ground; the trader on a tab of his own), the rod, its reel and the hook in the middle with the card of what's pointed at.
  Things are dragged from grid to grid; a double click sends one across, a right click lists what can be done with it.
  A car has two halves: the big things that lie in it, a card each, and under them one page of squares for all the small ones.
  Each place looks like what it is: a canvas backpack, a carpeted boot, a pickup's tread plate, leather seats, a plastic tub, a market's planks,
  the ground (tools/assets/ui_textures.py makes the pictures). bag.lua makes the data (p.inv) and does the moves. -->
<template>
  <div class="bfi" data-drop="ground" @contextmenu.prevent @pointerdown="menu = null">
    <div v-if="inv" class="bfi-table" :style="{ zoom }">
      <!-- what you stand at -->
      <div class="bfi-panel bfi-left" data-drop="none">
        <!-- (a thing dropped on the shop's tab is sold; held over a tab for a moment, it opens) -->
        <div v-if="shop" class="bfi-tabs">
          <button :class="{ on: tab === 'near' }" data-tab="near" @click="tab = 'near'">Around you</button>
          <button :class="{ on: tab === 'shop', over: over === 'shop' && tab !== 'shop' }" data-tab="shop" data-drop="shop" @click="tab = 'shop'"><BngIcon :type="icons.shoppingCart" />Shop</button>
        </div>
        <div class="bfi-scroll">
          <div v-for="s in sides" :key="s.id" class="bfi-side" :class="['m-' + s.kind, { over: over === s.id }]" :data-drop="s.id">
            <div class="bfi-head">
              <h2>{{ s.name }}</h2><span class="note">{{ s.note }}</span>
              <span class="grow"></span>
              <template v-if="s.kind === 'shop'">
                <button v-if="p.sellCount" class="bfi-btn quiet" @click="call('uiSellAll(true)')">Sell all but golden</button>
                <button class="bfi-btn" :disabled="!p.sellCount" @click="call('uiSellAll(false)')">Sell all fish · ${{ p.sellValue }}</button>
              </template>
              <span v-else-if="s.load" class="load">{{ s.load }}</span>
            </div>
            <div v-if="s.full !== undefined" class="bfi-bar"><i :class="{ hot: s.full > 0.9 }" :style="{ width: 100 * s.full + '%' }"></i></div>
            <div v-if="s.kind === 'shop' && mkt.orders && mkt.orders.length" class="bfi-orders">
              <span class="lbl">Wanted today</span>
              <span v-for="(o, k) in mkt.orders" :key="k" class="order" :class="{ done: o.got >= o.count }">
                <img :src="icon('fish_' + o.species)" />{{ o.got }}/{{ o.count }} {{ o.name }}
                <em>{{ o.grade === 'Any' ? '' : o.grade.toLowerCase() + '+ · ' }}×{{ o.mult.toFixed(1) }}</em>
              </span>
            </div>
            <!-- a car: the big things that lie in it, a card each; under them the small ones on squares. The cooler: its tackle tray -->
            <template v-for="b in s.big || []" :key="b.id">
            <span class="lbl big">{{ b.name }}</span>
            <div class="bfi-cards" :class="{ seat: /seat/i.test(b.name), bed: /bed/i.test(b.name), over: over === s.id + '#' + b.id }" :data-drop="s.id + '#' + b.id">
              <div v-for="it in b.items" :key="it.id" class="bfi-item card" :class="tileClass(it)" :data-into="boxOf(it)"
                @pointerdown.stop="grab($event, it)" @pointerenter="hover = it" @pointerleave="hover === it && (hover = null)">
                <img :src="icon(it.icon)" /><span class="nm">{{ it.name }}</span><span class="kg">{{ it.weight }}</span>
                <i v-if="barOf(it)" class="cond" :class="{ level: it.fresh === undefined }"><u :style="barOf(it)"></u></i>
                <b v-if="it.sell" class="cost" :class="{ want: it.order }">${{ it.price }}</b>
              </div>
              <span v-if="!b.items.length" class="none">Nothing big in it</span>
            </div>
            </template>
            <div v-if="s.comps" class="bfi-comps">
              <div v-for="c in s.comps" :key="c.id" class="bfi-comp">
                <span class="lbl">{{ c.name }}<button v-if="s.kind === 'car' && s.items.length > 1" class="bfi-sort" @click="call(`uiSort(${q(s.id)})`)">Sort</button></span>
                <div class="bfi-grid real" :style="{ width: c.cols * CELL + 'px', height: c.rows * CELL + 'px',
                  gridTemplateColumns: `repeat(${c.cols}, ${CELL}px)`, gridTemplateRows: `repeat(${c.rows}, ${CELL}px)` }">
                  <i v-for="n in c.cols * c.rows" :key="'c' + n" class="cell" :data-drop="s.id"
                    :data-cell="`${c.id}.${((n - 1) % c.cols) + 1}.${Math.floor((n - 1) / c.cols) + 1}`"
                    :style="{ gridColumn: ((n - 1) % c.cols) + 1, gridRow: Math.floor((n - 1) / c.cols) + 1 }"></i>
                  <i v-if="aim && aim.side === s.id && aim.comp === c.id" class="aim" :class="{ no: !aim.ok }"
                    :style="{ gridColumn: `${aim.x} / span ${aim.w}`, gridRow: `${aim.y} / span ${aim.h}` }"></i>
                  <div v-for="it in s.items.filter(i => i.comp === c.id)" :key="it.id" class="bfi-item" :class="tileClass(it)"
                    :style="{ gridColumn: `${it.x} / span ${it.w}`, gridRow: `${it.y} / span ${it.h}` }"
                    @pointerdown.stop="grab($event, it)" @pointerenter="hover = it" @pointerleave="hover === it && (hover = null)">
                    <img :src="icon(it.icon)" />
                    <i v-if="barOf(it)" class="cond" :class="{ level: it.fresh === undefined }"><u :style="barOf(it)"></u></i>
                    <b v-if="it.count >= 0" class="n">{{ it.count }}</b>
                    <b v-if="it.sell" class="cost" :class="{ want: it.order }">${{ it.price }}</b>
                  </div>
                </div>
              </div>
            </div>
            <span v-if="s.kind === 'box' && s.comps" class="lbl under">Fish and ice, by weight</span>
            <template v-for="g in shelves(s)" :key="g.name">
            <span v-if="g.name" class="lbl shelf">{{ g.name }}</span>
            <div class="bfi-grid" :class="{ low: s.kind === 'ground' || s.comps, shelf: g.name }">
              <div v-for="it in g.items" :key="it.id" class="bfi-item" :class="tileClass(it)" :style="tileStyle(it)" :data-into="boxOf(it)"
                @pointerdown.stop="grab($event, it)" @pointerenter="hover = it" @pointerleave="hover === it && (hover = null)">
                <img :src="icon(it.icon)" />
                <i v-if="barOf(it)" class="cond" :class="{ level: it.fresh === undefined }"><u :style="barOf(it)"></u></i>
                <b v-if="it.count >= 0" class="n">{{ it.count }}</b>
                <b v-if="s.kind === 'shop' || it.sell" class="cost" :class="{ poor: it.poor, want: it.order }">${{ it.price }}</b>
              </div>
            </div>
            </template>
          </div>
        </div>
        <!-- what's yours but out of reach, and the nearest market -->
        <div class="bfi-foot">
          <div v-for="b in far" :key="b.kind" class="line">
            <img :src="icon(b.kind)" /><span>{{ b.where || b.name + ': left at home' }}</span><span class="grow"></span>
            <button v-if="p.walking && b.recover" class="bfi-btn quiet" :disabled="p.money < p.recoverPrice"
              @click="call(`uiRecoverBox('${b.kind}')`)">Have it brought · ${{ p.recoverPrice }}</button>
            <button v-else-if="p.walking && !b.out" class="bfi-btn quiet" @click="call(`uiBringBox('${b.kind}')`)">Set it down here</button>
          </div>
          <div v-if="p.boat" class="line">
            <img :src="icon('camp_boat')" /><span>{{ p.boat.where }}</span><span class="grow"></span>
            <button v-if="p.walking && p.boat.recover" class="bfi-btn quiet" :disabled="p.money < p.recoverPrice"
              @click="call('uiRecoverBoat()')">Have it brought · ${{ p.recoverPrice }}</button>
          </div>
          <div v-if="!mkt.shop" class="line">
            <BngIcon :type="icons.shoppingCart" />
            <span v-if="mkt.name">{{ mkt.name }} buys and sells · {{ mkt.where }}</span>
            <span v-else>{{ mkt.searching ? 'Looking for a market near you…' : 'No market known yet' }}</span>
            <span class="grow"></span>
            <button v-if="mkt.name && mkt.gps" class="bfi-btn quiet" @click="call('uiGps()')">Set the GPS</button>
          </div>
        </div>
      </div>

      <!-- the rod in your hand, the bait on the hook, and what's pointed at -->
      <div class="bfi-mid" data-drop="none">
        <div class="bfi-gear">
          <div class="bfi-equip rod" :class="{ over: over === 'hand' }" data-drop="hand">
            <span class="lbl">Rod</span>
            <div v-if="inv.hand" class="fill" @pointerdown.stop="grab($event, inv.hand)" @pointerenter="hover = inv.hand"
              @pointerleave="hover === inv.hand && (hover = null)"><img :src="icon(inv.hand.icon)" /></div>
          </div>
          <div class="bfi-equip reel" :class="{ over: over === 'reel' }" data-drop="reel">
            <span class="lbl">Reel</span>
            <div v-if="inv.reel" class="fill still" @pointerenter="hover = inv.reel" @pointerleave="hover === inv.reel && (hover = null)"><img :src="icon(inv.reel.icon)" /></div>
          </div>
          <div class="bfi-equip hook" :class="{ over: over === 'hook' }" data-drop="hook">
            <span class="lbl">Hook</span>
            <div v-if="inv.hook" class="fill" @pointerdown.stop="grab($event, inv.hook, 'hook')" @pointerenter="hover = inv.hook"
              @pointerleave="hover === inv.hook && (hover = null)"><img :src="icon(inv.hook.icon)" /><b class="n">{{ inv.hook.count }}</b></div>
            <span v-else class="bare">Bare</span>
          </div>
        </div>
        <div v-if="inv.holds" class="bfi-holds">Together they hold fish up to <b>{{ inv.holds }}</b></div>
        <!-- what you carry in your hands: it's no longer on the ground, nor put away -->
        <div class="bfi-equip hands" :class="{ over: over === 'hands', full: inv.held }" data-drop="hands">
          <span class="lbl">In your hands</span>
          <template v-if="inv.held">
            <div class="fill" @pointerdown.stop="grab($event, inv.held)" @pointerenter="hover = inv.held" @pointerleave="hover === inv.held && (hover = null)"><img :src="icon(inv.held.icon)" /></div>
            <span class="what">{{ inv.held.name }}</span>
          </template>
          <span v-else class="bare">{{ inv.hand && inv.hand.inHand ? 'Your rod' : 'Nothing' }}</span>
        </div>
        <div class="bfi-card">
          <template v-if="card">
            <div class="pic"><img :src="icon(card.icon)" /></div>
            <h3 :class="{ gold: card.gold }">{{ card.name }}</h3>
            <div class="meta">{{ card.weight }}<template v-if="card.grade"> · {{ card.grade }}</template><template v-if="card.trophy"> · Trophy</template><template v-if="card.alive"> · alive</template></div>
            <div v-if="barOf(card)" class="bfi-bar big"><i :style="barOf(card)"></i></div>
            <p v-if="card.desc">{{ card.desc }}</p>
            <dl v-if="card.facts && card.facts.length"><template v-for="f in card.facts" :key="f.k"><dt>{{ f.k }}</dt><dd>{{ f.v }}</dd></template></dl>
            <div v-if="card.price !== undefined" class="price" :class="{ poor: card.poor }">${{ card.price }}
              <em v-if="card.order">wanted today</em><em v-else-if="card.away">+15 % from afar</em><em v-else-if="card.why">{{ card.why }}</em><em v-else-if="card.src !== 'shop' && !card.sell">at a market</em></div>
          </template>
          <div v-else class="idle">
            <div><kbd>Drag</kbd> from one side to the other, on a number, or outside the panels to drop it</div>
            <div><kbd>Double click</kbd> sends it across</div>
            <div><kbd>Right click</kbd> what you can do with it, and how many</div>
            <div><kbd>Shift</kbd> + drag chooses how many, <kbd>Ctrl</kbd> + drag takes half</div>
            <div><kbd>1</kbd> … <kbd>8</kbd> pointed at a thing: on that slot</div>
            <div><kbd>G</kbd> pointed at a thing: drop it</div>
          </div>
        </div>
      </div>

      <!-- your backpack -->
      <div class="bfi-panel bfi-right" data-drop="bag" :class="{ over: over === 'bag' }">
        <div class="bfi-head"><h2>Backpack</h2><span class="grow"></span><span class="load" :class="{ over: inv.kg > inv.cap }">{{ inv.weight }}<template v-if="inv.kg > inv.cap"> · slows you</template></span>
          <span class="cash">${{ p.money }}</span><button class="bfi-x" @click="close"><BngIcon :type="icons.xmarkBold" /></button></div>
        <div class="bfi-bar"><i :class="{ hot: inv.kg > inv.cap }" :style="{ width: Math.min(100, 100 * inv.kg / inv.most) + '%' }"></i><i class="mark" :style="{ left: 100 * inv.cap / inv.most + '%' }"></i></div>
        <div class="bfi-scroll">
          <div class="bfi-grid tall">
            <div v-for="it in inv.pack" :key="it.id" class="bfi-item" :class="tileClass(it)" :style="tileStyle(it)" :data-into="boxOf(it)"
              @pointerdown.stop="grab($event, it)" @pointerenter="hover = it" @pointerleave="hover === it && (hover = null)">
              <img :src="icon(it.icon)" />
              <i v-if="barOf(it)" class="cond" :class="{ level: it.fresh === undefined }"><u :style="barOf(it)"></u></i>
              <b v-if="it.count >= 0" class="n">{{ it.count }}</b>
              <b v-if="it.slot" class="s">{{ it.slot }}</b>
              <b v-if="it.sell" class="cost" :class="{ want: it.order }">${{ it.price }}</b>
            </div>
          </div>
        </div>
        <div class="bfi-slots" data-drop="none">
          <div v-for="(s, i) in p.hotbar" :key="i" class="slot" :class="{ over: overSlot === i + 1, none: s.empty, held: s.held }" :data-slot="i + 1" :data-into="slotBox(s)"
            @pointerdown.stop="s.kind === 'held' ? grab($event, inv.held) : !s.empty && grab($event, slotItem(s, i + 1), 'slot')">
            <b class="s">{{ i + 1 }}</b>
            <img v-if="!s.empty && s.id !== 'none'" :src="icon(slotIcon(s))" /><span v-else-if="!s.empty" class="bare">Bare</span>
            <b v-if="s.count > 0" class="n">{{ s.count }}</b>
          </div>
        </div>
      </div>

      <div v-if="said" class="bfi-toast">{{ said }}</div>
    </div>

    <div v-if="menu" class="bfi-menu" :style="{ left: menu.x + 'px', top: menu.y + 'px', zoom: 1 }" @pointerdown.stop>
      <div class="ttl">{{ menu.item.name }}</div>
      <div v-if="menu.max > 1" class="many">
        <button @click="menu.n = Math.max(1, menu.n - 1)">−</button>
        <input type="range" min="1" :max="menu.max" v-model.number="menu.n" />
        <button @click="menu.n = Math.min(menu.max, menu.n + 1)">+</button>
        <b>{{ menu.n }}<small>/{{ menu.max }}</small></b>
      </div>
      <button v-for="a in menu.acts" :key="a.t" class="act" @click="act(a)">{{ a.t }}</button>
    </div>
    <div v-if="drag && drag.moved" class="bfi-ghost" :style="ghostStyle"><img :src="icon(drag.item.icon)" /></div>
  </div>
</template>

<script setup>
import { ref, computed, onMounted, onUnmounted } from "vue"
import { useEvents } from "@/services/events"
import { BngIcon, icons } from "@/common/components/base"

const ICONS = "/ui/modules/apps/BeamNGFishingHud/icons/"
const CELL = 50                   // px: a cell of the grids (before zoom)
const events = useEvents()
const p = ref(null)
const inv = computed(() => p.value && p.value.inv)
const mkt = computed(() => (p.value && p.value.market) || {})
const list = v => (Array.isArray(v) ? v : [])          // (an empty Lua table arrives as {})
const icon = name => ICONS + name + ".png"
const q = v => JSON.stringify(String(v))

function lua(cmd) {
  if (window.bngApi && window.bngApi.engineLua) window.bngApi.engineLua(`if beamngFishing_core then ${cmd} end`)
}
const call = fn => lua(`beamngFishing_core.${fn}`)
const close = () => call("uiClose()")

// yours, out of reach: with where they are (p.boxes)
const far = computed(() => {
  const kinds = inv.value ? inv.value.far : []
  return list(p.value && p.value.boxes).filter(b => kinds.includes(b.kind))
})

/* the tiles */
const tileStyle = it => ({ gridColumn: "span " + it.w, gridRow: "span " + it.h })
const unplaced = s => (s.comps ? s.items.filter(i => !i.comp) : s.items)     // (the cooler's: its fish, under the tray)
// the shop on a tab of its own (at a stall or a pump it's what you came for: open first), its goods by shelves
const picked = ref(null)
const shop = computed(() => (inv.value ? inv.value.sides.find(s => s.kind === "shop") : null))
const tab = computed({ get: () => (!shop.value ? "near" : picked.value || (/^(market|pump)$/.test(mkt.value.shop) ? "shop" : "near")), set: v => { picked.value = v } })
const sides = computed(() => inv.value.sides.filter(s => (s.kind === "shop") === (tab.value === "shop")))
const SHELVES = [["Bait and ice", ["bait", "ice"]], ["Rods and reels", ["rod", "reel"]], ["For the catch", ["cooler", "box"]], ["Camp and tools", ["camp"]]]
function shelves(s) {
  const items = unplaced(s)
  if (s.kind === "car") return []
  if (s.kind !== "shop") return [{ name: "", items }]
  const out = SHELVES.map(([name, kinds]) => ({ name, items: items.filter(i => kinds.includes(i.buyKind)) }))
  const rest = items.filter(i => !SHELVES.some(([, kinds]) => kinds.includes(i.buyKind)))
  if (rest.length) out.push({ name: "More", items: rest })
  return out.filter(g => g.items.length)
}
const tileClass = it => ({ into: over.value && over.value === boxOf(it), gold: it.gold, want: it.order, poor: it.poor, held: it.held, lifted: drag.value && drag.value.moved && same(drag.value.item, it) })
const everything = s => [...(s.big || []).flatMap(b => b.items), ...s.items]      // (all that's in a place)
const same = (a, b) => a && b && a.src === b.src && a.id === b.id
// the bar on a thing's picture: how fresh a fish is; how charged, how full (in its colour), how worn a thing of the road is
const FILL = { fuel: "#d9a53c", oil: "#8a5a2b", coolant: "#46c871", water: "#9cc4de" }
const barOf = it => {
  if (it.fresh !== undefined) return freshStyle(it)
  if (it.level === undefined || it.level === null) return null
  return { width: 100 * Math.max(it.level > 0 ? 0.04 : 0, it.level) + "%", background: FILL[it.tone] || `hsl(${Math.round(115 * it.level)}, 60%, 48%)` }
}
const freshStyle = it => ({ width: 100 * Math.max(0.03, it.fresh) + "%", background: `hsl(${Math.round(115 * it.fresh)}, 55%, 48%)` })
const slotIcon = s => s.icon || "bait_" + s.id
const slotItem = (s, n) => ({ src: "bag", id: "slot" + n, slotNo: n, refKind: s.kind, ref: s.id, kind: s.kind, name: s.name, icon: slotIcon(s), w: 2, h: 2 })

/* the card: what's pointed at now (fresh data: a view arrives after each move) */
const hover = ref(null)
const all = computed(() => (inv.value ? [...inv.value.pack, ...inv.value.sides.flatMap(everything), inv.value.hand, inv.value.reel, inv.value.hook, inv.value.held].filter(Boolean) : []))
const card = computed(() => (hover.value && !(drag.value && drag.value.moved) ? all.value.find(i => same(i, hover.value)) || null : null))

/* what can be done with a thing */
const move = (it, to, n) => call(`uiMove(${q(it.src)}, ${q(it.id)}, ${q(to)}${n ? ", " + n : ""})`)
// how many there are of it to choose from (a pack of bait, bags of ice, the same camp gear)
const stack = it => (it.src !== "shop" && (it.kind === "bait" || it.kind === "ice" || it.kind === "camp" || it.kind === "reel") && it.count > 1 ? it.count : 1)
const buy = (it, into) => call(`uiBuy(${q(it.buyKind)}, ${it.buyKind === "cooler" ? it.buyId : q(it.buyId)}${into ? ", 'bag'" : ""})`)
const hold = it => call(`uiHold(${q(it.src)}, ${q(it.id)})`)
const equip = it => call(`uiEquipRod(${q(it.ref)})`)
const bait = it => call(`uiSelectBait(${q(it.ref)})`)
const mount = it => move(it, "reel")
const toSlot = (it, n) => it.src === "held" ? call(`uiStow(${n})`) : it.kind === "reel" ? say("A reel goes on a rod, not on a number") : call(`uiSetSlot(${n}, ${q(it.refKind)}, ${q(it.ref)})`)
const side = kind => inv.value.sides.find(s => s.kind === kind)
const takes = (s, it) => s.kind === "car" ? !(s.note || "").startsWith("not on") : s.kind === "box" && (it.kind === "fish" || (s.id === "box:cooler" && (it.kind === "ice" || it.small)))

function across(it) {                                  // (a double click)
  if (it.src === "shop") return buy(it, true)
  if (it.src !== "bag") return move(it, "bag")
  if (it.kind === "rod") return equip(it)
  if (it.kind === "reel") return mount(it)
  if (it.kind === "bait") return bait(it)
  if (it.sell && it.group !== "gear" && side("shop")) return move(it, "shop")      // (your own gear only when it's meant)
  const to = inv.value.sides.find(s => takes(s, it) && !(s.id === "box:" + it.kind))
  if (to) move(it, to.id)
  else hold(it)
}

function actions(it, from) {
  const out = []
  const add = (t, f) => out.push({ t, f })
  if (it.src === "shop") {
    add(`Buy · $${it.price}`, () => buy(it, true))
    if (it.buyKind !== "cooler") add("Buy, set it down here", () => buy(it, false))
    return out
  }
  if (from === "slot") {                               // (what the slot points at, and the slot itself)
    const real = all.value.find(i => i.src === "bag" && i.refKind === it.refKind && i.ref === it.ref)
    if (real) out.push(...actions(real))
    add("Clear this slot", () => call(`uiSetSlot(${it.slotNo})`))
    return out
  }
  if (it.read) add("Read it", () => call(`uiRead(${q(it.src)}, ${q(it.id)})`))
  const sells = it.sell && side("shop")
  if (sells && it.group !== "gear") add(`Sell · $${it.price}`, () => move(it, "shop"))
  if (from === "hook") add("Bare hook", () => call("uiSelectBait('none')"))
  else if (it.src === "bag" && it.kind === "rod" && !same(it, inv.value.hand)) add("Use this rod", () => equip(it))
  else if (it.src === "bag" && it.kind === "bait") add("On the hook", () => bait(it))
  else if (it.kind === "reel" && inv.value.hand) add("On the " + inv.value.hand.name, () => mount(it))
  if (it.src !== "bag") add(it.held ? "Put it away" : "Into the backpack", n => move(it, "bag", n))
  if (!it.held && (it.src !== "bag" || (it.kind !== "rod" && it.kind !== "bait"))) add("Into your hands", () => hold(it))
  for (const s of inv.value.sides) if (s.id !== it.src && takes(s, it) && s.id !== "box:" + it.kind) add("Into the " + s.name, n => move(it, s.id, n))
  if (it.src !== "ground" || it.held) add("Drop", n => (it.held ? call("dropHeld()") : move(it, "ground", n)))
  if (sells && it.group === "gear") add(`Sell · $${it.price}`, () => sure(it))     // (last: not where the hand goes first)
  return out
}

/* dragging (pointer events: the page's own drag and drop is unreliable in the game) */
const drag = ref(null)            // { item, from, x, y, sx, sy, moved }
const over = ref(null)            // where it would go
const overSlot = ref(0)
const aim = ref(null)             // the squares it would take, in a car or a tray: { side, comp, x, y, w, h, ok }
const menu = ref(null)
let last = { id: null, at: 0 }
const ghostStyle = computed(() => ({ left: drag.value.x + "px", top: drag.value.y + "px",
  width: drag.value.item.w * CELL * zoom.value + "px", height: drag.value.item.h * CELL * zoom.value + "px" }))

function openMenu(item, acts, max, x, y, n) {
  menu.value = { item, acts, max, n: n || (item.kind === "bait" ? max : 1), x: Math.min(x, window.innerWidth - 260),
    y: Math.max(8, Math.min(y, window.innerHeight - 44 * (acts.length + (max > 1 ? 2.4 : 1.2)))) }
}
let menuAt = { x: 0, y: 0 }
function act(a) {
  const n = menu.value.max > 1 ? menu.value.n : 0
  menuAt = { x: menu.value.x, y: menu.value.y }
  menu.value = null
  a.f(n)
}
// (your own gear is asked twice about before it's sold)
const sure = (it, x, y) => openMenu(it, [{ t: `Sure? Sell it for $${it.price}`, f: () => move(it, "shop") }], 1, x ?? menuAt.x, y ?? menuAt.y)

function under(x, y) {
  const el = document.elementFromPoint(x, y)
  const s = el && el.closest ? el.closest("[data-slot]") : null
  const d = el && el.closest ? el.closest("[data-drop]") : null
  // (let go on the cooler's own picture, wherever that is: into the cooler, not beside it)
  const c = el && el.closest ? el.closest("[data-into]") : null, it = drag.value && drag.value.item || held
  const box = c && it && c.dataset.into !== "box:" + it.icon && inv.value.sides.find(v => v.id === c.dataset.into)
  if (box && it.src !== box.id && takes(box, it)) return { slot: 0, to: box.id, into: true, x, y }
  return { slot: s ? Number(s.dataset.slot) : 0, to: d ? d.dataset.drop : "none", x, y }
}
// A thing that holds others (the cooler, a net; its picture has its container's name): where they go, or undefined. As a number of the bar as well, for what can only go in there.
const boxOf = it => (it.src !== "shop" && inv.value.sides.some(s => s.id === "box:" + it.icon) ? "box:" + it.icon : undefined)
const slotBox = s => (drag.value && drag.value.item.kind === "fish" && !s.empty ? boxOf({ icon: slotIcon(s) }) : undefined)
let held = null                   // (what was dragged, as it's let go)
// Which squares of a car's page or a tray it would take, the thing held by its middle, or null: none in particular (a big thing; taken squares in a car: it finds others).
function aimAt(x, y, it) {
  const el = document.elementsFromPoint(x, y).find(e => e.dataset && e.dataset.cell)
  if (!el) return null
  const [comp, cx, cy] = el.dataset.cell.split(".")
  const s = inv.value.sides.find(v => v.id === el.dataset.drop)
  const c = s && s.comps && s.comps.find(v => v.id === comp)
  if (!c || (comp === "tray" ? !it.small : it.big)) return null     // (the tray: small tackle only)
  const w = Math.min(it.w, c.cols), h = Math.min(it.h, c.rows)
  const at = { side: s.id, comp, w, h, x: Math.max(1, Math.min(c.cols - w + 1, cx - Math.floor((w - 1) / 2))),
    y: Math.max(1, Math.min(c.rows - h + 1, cy - Math.floor((h - 1) / 2))) }
  at.ok = it.w <= c.cols && it.h <= c.rows && !s.items.some(o => o.comp === comp && !same(o, it)
    && at.x < o.x + o.w && o.x < at.x + w && at.y < o.y + o.h && o.y < at.y + h)
  return at.ok || comp === "tray" ? at : null
}
function grab(e, item, from) {
  menu.value = null
  if (e.button === 2) {
    const real = from === "slot" ? all.value.find(i => i.src === "bag" && i.refKind === item.refKind && i.ref === item.ref) || item : item
    openMenu(real, actions(item, from), stack(real), e.clientX, e.clientY)
    return
  }
  if (e.button !== 0) return
  e.preventDefault()
  drag.value = { item, from, x: e.clientX, y: e.clientY, sx: e.clientX, sy: e.clientY, moved: false }
  window.addEventListener("pointermove", onMove)
  window.addEventListener("pointerup", onUp)
}
function onMove(e) {
  const d = drag.value
  if (!d) return
  d.x = e.clientX
  d.y = e.clientY
  if (Math.abs(d.x - d.sx) + Math.abs(d.y - d.sy) > 6) d.moved = true
  if (!d.moved) return
  const u = under(d.x, d.y)
  overSlot.value = u.slot
  aim.value = u.slot || u.into ? null : aimAt(d.x, d.y, d.item)
  over.value = u.slot || aim.value ? null : u.to
  const el = document.elementFromPoint(d.x, d.y), on = el && el.closest && el.closest("[data-tab]")
  overTab(on ? on.dataset.tab : null)
}
// (what you drag, held over a tab for a moment: it opens)
let tabOver = null, tabTimer = null
function overTab(id) {
  if (id === tabOver) return
  tabOver = id
  clearTimeout(tabTimer)
  if (id && id !== tab.value) tabTimer = setTimeout(() => { tab.value = id }, 550)
}
function onUp(e) {
  window.removeEventListener("pointermove", onMove)
  window.removeEventListener("pointerup", onUp)
  const d = drag.value
  held = d && d.item
  const u = under(e.clientX, e.clientY)
  held = null
  overTab(null)
  drag.value = null
  aim.value = null
  over.value = null
  overSlot.value = 0
  if (!d) return
  if (!d.moved) {
    const now = performance.now()
    if (last.id === d.item.src + d.item.id && now - last.at < 380 && d.from !== "slot") {
      last.id = null
      if (d.from !== "hook" && !same(d.item, inv.value.hand)) across(d.item)
    } else last = { id: d.item.src + d.item.id, at: now }
    return
  }
  const many = u.slot || d.from === "slot" || !/^(bag|ground|car:|box:)/.test(u.to) || u.to === d.item.src ? 1 : stack(d.item)
  const at = u.slot || u.into ? null : aimAt(e.clientX, e.clientY, d.item)
  if (at) u.to = `${at.side}#${at.comp}.${at.x}.${at.y}`
  if (many > 1 && e.shiftKey) openMenu(d.item, [{ t: u.to === "ground" ? "Drop" : "Move", f: n => move(d.item, u.to, n) }], many, e.clientX, e.clientY, Math.ceil(many / 2))
  else if (many > 1 && e.ctrlKey) move(d.item, u.to, Math.ceil(many / 2))
  else drop(d.item, d.from, u)
}
function drop(it, from, u) {
  if (u.slot) {
    if (it.src === "bag" || it.src === "held") toSlot(it, u.slot)
    else if (it.src === "shop") buy(it, true)
    else move(it, "bag")
    return
  }
  if (from === "slot") { if (u.to !== "none") call(`uiSetSlot(${it.slotNo})`); return }
  if (u.to === "none" || u.to === it.src) { if (from === "hook" && u.to === "bag") call("uiSelectBait('none')"); return }
  if (u.to === "hand") { if (it.kind === "rod" && it.src === "bag") equip(it); return }
  if (u.to === "hands") { if (it.src !== "shop" && it.src !== "held") it.kind === "rod" && it.src === "bag" ? equip(it) : it.kind === "bait" && it.src === "bag" ? bait(it) : hold(it); return }
  if (u.to === "reel") { if (it.kind === "reel" && it.src !== "shop") mount(it); return }
  if (u.to === "hook") { if (it.kind === "bait" && it.src === "bag") bait(it); return }
  if (it.src === "shop") { if (u.to === "bag" || u.to === "ground") buy(it, u.to === "bag"); return }
  if (u.to === "shop" && it.sell && it.group === "gear") return sure(it, u.x, u.y)
  move(it, u.to)
}

function onKey(e) {
  if (e.repeat) return
  if (e.key === "Escape" && menu.value) { menu.value = null; e.preventDefault(); return }
  if (e.key === "Escape" || e.key === "i" || e.key === "I") { e.preventDefault(); close(); return }
  if ((e.key === "z" || e.key === "Z") && inv.value && inv.value.held) { e.preventDefault(); move(inv.value.held, "bag"); return }
  if (card.value && card.value.src !== "ground" && card.value.src !== "shop" && (e.key === "g" || e.key === "G" || e.key === "Delete")) { e.preventDefault(); move(card.value, "ground") }
  if (card.value && /^(bag|held)$/.test(card.value.src) && /^[1-8]$/.test(e.key)) { e.preventDefault(); toSlot(card.value, e.key) }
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
  if (data) {
    data.market = data.market || {}
    data.market.orders = list(data.market.orders)
    if (data.inv) {
      const v = data.inv
      v.pack = list(v.pack)
      v.sides = list(v.sides)
      v.far = list(v.far)
      for (const s of v.sides) { s.items = list(s.items); s.big = list(s.big); for (const b of s.big) b.items = list(b.items) }
      for (const i of [...v.pack, ...v.sides.flatMap(everything), v.hand, v.reel, v.hook, v.held]) if (i) i.facts = list(i.facts)
    }
  }
  p.value = data
})

const zoom = ref(1)
const fit = () => { zoom.value = Math.max(0.6, Math.min(2.6, window.innerHeight / 1080, window.innerWidth / 1760)) }
let timer = null
onMounted(() => {
  window.addEventListener("keydown", onKey)
  window.addEventListener("resize", fit)
  fit()
  lua("beamngFishing_core.menuOpened(true)")
  timer = setInterval(() => { if (!drag.value) lua("beamngFishing_core.requestProfile()") }, 2000)   // (the world goes on: fish spoil, cars leave)
})
onUnmounted(() => {
  clearInterval(timer)
  clearTimeout(sayTimer)
  clearTimeout(tabTimer)
  window.removeEventListener("keydown", onKey)
  window.removeEventListener("resize", fit)
  window.removeEventListener("pointermove", onMove)
  window.removeEventListener("pointerup", onUp)
  lua("beamngFishing_core.menuOpened(false)")
})
</script>

<style scoped lang="scss">
$cell: 50px;
$text: var(--bng-off-white);
$muted: rgba(var(--bng-off-white-rgb), 0.55);
$line: rgba(255, 255, 255, 0.055);
$accent: var(--bng-orange-b400);
$head: Overpass, var(--fnt-defs);
/* what things are made of (768 px pictures shown at 576: sharp at 1440p, where the table is a third bigger) */
$canvas: url("/ui/modules/apps/BeamNGFishingHud/textures/canvas.webp");
$lining: url("/ui/modules/apps/BeamNGFishingHud/textures/lining.webp");
$carpet: url("/ui/modules/apps/BeamNGFishingHud/textures/carpet.webp");
$tread: url("/ui/modules/apps/BeamNGFishingHud/textures/tread.webp");
$leather: url("/ui/modules/apps/BeamNGFishingHud/textures/leather.webp");
$planks: url("/ui/modules/apps/BeamNGFishingHud/textures/planks.webp");
$ground: url("/ui/modules/apps/BeamNGFishingHud/textures/ground.webp");
$tub: url("/ui/modules/apps/BeamNGFishingHud/textures/tub.webp");
$steel: url("/ui/modules/apps/BeamNGFishingHud/textures/steel.webp");
$plate: url("/ui/modules/apps/BeamNGFishingHud/textures/plate.webp");
$paper: url("/ui/modules/apps/BeamNGFishingHud/textures/paper.webp");
$worn: linear-gradient(180deg, rgba(255, 255, 255, 0.05), rgba(0, 0, 0, 0) 22%, rgba(0, 0, 0, 0.38));      /* lit from above */
$thread: rgba(190, 182, 156, 0.22);
/* a cell's edges: a groove, dark with a light lip */
$groove-x: linear-gradient(90deg, rgba(0, 0, 0, 0.42) 1px, rgba(255, 255, 255, 0.035) 1px, rgba(255, 255, 255, 0.035) 2px, transparent 2px);
$groove-y: linear-gradient(180deg, rgba(0, 0, 0, 0.42) 1px, rgba(255, 255, 255, 0.035) 1px, rgba(255, 255, 255, 0.035) 2px, transparent 2px);
$sunk: inset 0 0 0 1px rgba(0, 0, 0, 0.65), inset 0 3px 12px rgba(0, 0, 0, 0.65), 0 1px 0 rgba(255, 255, 255, 0.07);

.bfi {
  position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; user-select: none;
  background: radial-gradient(ellipse at center, rgba(6, 8, 9, 0.55), rgba(6, 8, 9, 0.88)); color: $text; font: 400 15px/1.35 var(--fnt-defs);
}
.bfi-table { position: relative; display: flex; gap: 14px; height: 940px; }
.grow { flex: 1; }
.lbl { font-size: 12px; color: rgba(var(--bng-off-white-rgb), 0.7); text-shadow: 0 1px 2px #000; }
.bfi-panel {
  position: relative; width: 13 * $cell + 38px; box-sizing: border-box; display: flex; flex-direction: column; padding: 14px 12px 12px 18px;
  background-color: #1a1d1e; background-image: $worn, $plate; background-size: 100% 100%, 576px 576px;
  box-shadow: inset 0 0 0 1px rgba(255, 255, 255, 0.09), inset 0 2px 0 rgba(255, 255, 255, 0.07), inset 0 0 60px rgba(0, 0, 0, 0.45);
  clip-path: polygon(0 0, calc(100% - 18px) 0, 100% 18px, 100% 100%, 18px 100%, 0 calc(100% - 18px));
}
/* the backpack: canvas, its edge sewn round */
.bfi-right { background-image: $worn, $canvas;
  &::before { content: ""; position: absolute; left: 6px; top: 6px; right: 6px; bottom: 6px; border: 2px dashed $thread; pointer-events: none;
    clip-path: polygon(0 0, calc(100% - 16px) 0, 100% 16px, 100% 100%, 16px 100%, 0 calc(100% - 16px)); } }
.bfi-scroll { flex: 1; min-height: 0; overflow-y: scroll; margin-right: -6px;
  &::-webkit-scrollbar { width: 6px; } &::-webkit-scrollbar-thumb { background: rgba(255, 255, 255, 0.16); } }

/* the tabs: what's round you, and the shop */
.bfi-tabs { display: flex; gap: 4px; margin: -4px 6px 12px -4px; border-bottom: 1px solid rgba(255, 255, 255, 0.14);
  button { display: flex; align-items: center; gap: 7px; padding: 8px 18px 9px; border: 0; background: none; color: rgba(var(--bng-off-white-rgb), 0.7); font: 800 italic 18px/1.1 $head; cursor: pointer; margin-bottom: -1px; border-bottom: 3px solid transparent;
    &:hover { color: $text; } &.on { color: $text; border-color: $accent; } &.over { color: $text; background: rgba(255, 255, 255, 0.1); box-shadow: inset 0 0 0 2px $accent; } } }
.lbl.shelf { display: block; margin: 10px 0 4px; font-size: 13px; }
.bfi-grid.shelf { min-height: 0; }

/* a heading: the name, a note, how full */
.bfi-head { display: flex; align-items: center; gap: 10px; min-height: 32px; padding-right: 4px;
  h2 { margin: 0; font: 800 italic 20px/1.1 $head; white-space: nowrap; text-shadow: 0 2px 3px rgba(0, 0, 0, 0.8); }
  .note { font-size: 13px; color: rgba(var(--bng-off-white-rgb), 0.7); text-shadow: 0 1px 2px #000; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .load { font-size: 14px; font-weight: 600; white-space: nowrap; &.over { color: $accent; } }
  .cash { font: 800 italic 20px/1 $head; color: var(--bng-add-green-400); margin-left: 12px; }
}
.bfi-bar { position: relative; height: 4px; margin: 2px 6px 8px 0; background: rgba(0, 0, 0, 0.5); box-shadow: 0 1px 0 rgba(255, 255, 255, 0.08);
  i { display: block; height: 100%; background: rgba(var(--bng-off-white-rgb), 0.55); &.hot { background: $accent; } &.mark { position: absolute; top: -2px; bottom: -2px; width: 2px; height: auto; background: rgba(var(--bng-off-white-rgb), 0.9); } }
  &.big { height: 5px; margin: 8px 0 10px; } }
.bfi-side { padding: 0 0 14px; &.over .bfi-grid { box-shadow: inset 0 0 0 2px $accent; } }
.bfi-right.over .bfi-grid { box-shadow: inset 0 0 0 2px $accent; }

/* a car's places, side by side */
.bfi-comps { display: flex; flex-wrap: wrap; align-items: flex-start; gap: 8px 14px; }
.bfi-comp .lbl { display: block; margin-bottom: 3px; }
.lbl.under { display: block; margin: 8px 0 3px; }

/* the big things in a car: a card each, its picture, its name, what it weighs */
.lbl.big { display: block; margin: 2px 0 4px; }
.bfi-cards { display: flex; flex-wrap: wrap; gap: 6px; margin-bottom: 10px; min-height: 72px; padding: 5px; box-sizing: border-box; width: 13 * $cell;
  background-color: #141616; background-image: $carpet; background-size: 256px 256px; box-shadow: $sunk;
  &.seat { background-image: $leather; background-size: 576px 576px; } &.bed { background-image: $tread; background-size: 384px 384px; }
  .none { align-self: center; padding: 0 10px; font-size: 13px; color: rgba(var(--bng-off-white-rgb), 0.45); }
  .card { width: 208px; height: 62px; margin: 0; display: grid; grid-template-columns: 62px 1fr; grid-template-rows: 1fr 1fr; column-gap: 8px;
    img { position: static; grid-row: 1 / 3; width: 58px; height: 58px; margin: 2px; }
    .nm { align-self: end; font: 600 14px/1.15 var(--fnt-defs); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; padding-right: 8px; text-shadow: 0 1px 2px #000; }
    .kg { align-self: start; padding-top: 3px; font-size: 13px; color: rgba(var(--bng-off-white-rgb), 0.75); text-shadow: 0 1px 2px #000; }
    .cost { top: auto; right: 6px; bottom: 9px; } .cond { left: 70px; right: 6px; } } }
.bfi-side.over .bfi-cards, .bfi-cards.over { box-shadow: inset 0 0 0 2px $accent; }
.bfi-sort { margin-left: 10px; border: 0; padding: 2px 9px; font: 600 12px/1.2 var(--fnt-defs); color: $text; background: rgba(255, 255, 255, 0.12); cursor: pointer; &:hover { background: var(--bng-orange-500); } }
.bfi-item.into { box-shadow: inset 0 0 0 2px $accent; }

/* the cells */
.bfi-grid {
  display: grid; grid-template-columns: repeat(13, $cell); grid-auto-rows: $cell; grid-auto-flow: row dense; width: 13 * $cell; min-height: 2 * $cell;
  background-color: #141616; background-image: $groove-x, $groove-y, $lining; background-size: $cell $cell, $cell $cell, 384px 384px; box-shadow: $sunk;
  &.tall { min-height: 14 * $cell; }
  &.low { min-height: 2 * $cell; }
  &.real { min-height: 0; }
  .aim { z-index: 2; pointer-events: none; background: rgba(120, 210, 120, 0.25); box-shadow: inset 0 0 0 2px rgba(140, 225, 140, 0.8);
    &.no { background: rgba(230, 90, 80, 0.25); box-shadow: inset 0 0 0 2px rgba(240, 110, 95, 0.8); } }
}
/* (what the place is made of) */
.m-shop .bfi-grid { background-image: $groove-x, $groove-y, $planks; background-size: $cell $cell, $cell $cell, 576px 576px; }
.m-box .bfi-grid { background-image: $groove-x, $groove-y, $tub; background-size: $cell $cell, $cell $cell, 576px 576px; }
.m-ground .bfi-grid { background-image: $groove-x, $groove-y, $ground; background-size: $cell $cell, $cell $cell, 576px 576px; }
.m-car .bfi-grid { background-image: $groove-x, $groove-y, $carpet; background-size: $cell $cell, $cell $cell, 256px 256px; }
/* a thing: a tray of its own lying on it */
.bfi-item {
  position: relative; min-width: 0; min-height: 0; margin: 2px; cursor: grab; border-radius: 2px;
  background: linear-gradient(160deg, rgba(112, 119, 121, 0.5), rgba(58, 63, 65, 0.52));
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.24), inset 0 0 0 1px rgba(255, 255, 255, 0.09), 0 2px 5px rgba(0, 0, 0, 0.6);
  img { position: absolute; inset: 2px; width: calc(100% - 4px); height: calc(100% - 4px); object-fit: contain; pointer-events: none;
    filter: drop-shadow(0 3px 3px rgba(0, 0, 0, 0.6)); }
  &:hover { background: linear-gradient(160deg, rgba(184, 192, 194, 0.6), rgba(104, 112, 114, 0.55)); box-shadow: inset 0 0 0 1px rgba(255, 255, 255, 0.45), 0 3px 8px rgba(0, 0, 0, 0.7); }
  &.gold { background: linear-gradient(160deg, rgba(196, 154, 58, 0.5), rgba(104, 78, 26, 0.5)); }
  &.want { box-shadow: inset 0 0 0 1px $accent; }
  &.poor img { opacity: 0.45; }
  &.held { box-shadow: inset 0 0 0 1px rgba(255, 255, 255, 0.5); }
  &.lifted { opacity: 0.3; }
}
.n, .s, .cost { position: absolute; font: 600 12px/1 var(--fnt-defs); pointer-events: none; text-shadow: 0 1px 2px #000, 0 0 3px #000; }
.n { right: 4px; bottom: 6px; }
.s { left: 4px; top: 4px; color: $accent; }
.cost { right: 4px; top: 4px; color: var(--bng-add-green-400); &.poor { color: var(--bng-add-red-400, #ff6b5e); } &.want { color: $accent; } }
.cond.level { height: 5px; box-shadow: 0 0 0 1px rgba(0, 0, 0, 0.5); }
.cond { position: absolute; left: 3px; right: 3px; bottom: 2px; height: 3px; background: rgba(0, 0, 0, 0.55); u { display: block; height: 100%; } }

/* the middle: what you fish with, and the card */
.bfi-mid { width: 290px; display: flex; flex-direction: column; gap: 14px; }
.bfi-gear { display: flex; gap: 8px; }
.bfi-holds { margin: -8px 2px -6px; font-size: 13px; color: rgba(var(--bng-off-white-rgb), 0.8); text-shadow: 0 1px 2px #000; b { color: $text; } }
.bfi-equip {
  position: relative; height: 130px; background-color: #252a29; background-image: $worn, $steel; background-size: 100% 100%, 576px 576px;
  box-shadow: inset 0 0 0 1px rgba(255, 255, 255, 0.12), inset 0 2px 0 rgba(255, 255, 255, 0.08), inset 0 0 26px rgba(0, 0, 0, 0.55);
  &.rod { flex: 1; } &.reel { width: 84px; } &.hook { width: 70px; }
  .lbl { position: absolute; left: 8px; top: 6px; }
  .fill { position: absolute; inset: 14px 6px 4px; cursor: grab; img { width: 100%; height: 100%; object-fit: contain; pointer-events: none; filter: drop-shadow(0 4px 4px rgba(0, 0, 0, 0.6)); } }
  .fill.still { cursor: default; }
  .bare { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; color: $muted; font-size: 13px; }
  /* (what you carry: a low, wide one, its name beside it) */
  &.hands { height: 74px;
    .fill { inset: 20px auto 6px 8px; width: 104px; } .bare { inset: 14px 0 0; }
    .what { position: absolute; left: 122px; right: 10px; top: 20px; bottom: 6px; display: flex; align-items: center; font-weight: 600; font-size: 15px; line-height: 1.2; pointer-events: none; } }
  &.over { box-shadow: inset 0 0 0 2px $accent; }
}
/* a painted steel lid, a rivet in each corner that isn't cut */
$rivet: #a7afb0 0 18%, #59605f 40%, #171a1a 82%, transparent 100%;
.bfi-card {
  flex: 1; display: flex; flex-direction: column; padding: 24px 18px 20px; background-color: #252a29;
  background-image: radial-gradient(circle 5px at 12px 12px, $rivet), radial-gradient(circle 5px at 278px 12px, $rivet), $worn, $steel;
  background-size: 100% 100%, 100% 100%, 100% 100%, 576px 576px; background-position: 0 0, 0 0, 0 0, -140px -60px;
  box-shadow: inset 0 0 0 1px rgba(255, 255, 255, 0.1), inset 0 2px 0 rgba(255, 255, 255, 0.08), inset 0 0 50px rgba(0, 0, 0, 0.5);
  clip-path: polygon(0 0, 100% 0, 100% calc(100% - 18px), calc(100% - 18px) 100%, 0 100%);
  .pic { height: 170px; margin-bottom: 12px; img { width: 100%; height: 100%; object-fit: contain; filter: drop-shadow(0 8px 8px rgba(0, 0, 0, 0.6)); } }
  h3 { margin: 0; font: 800 italic 22px/1.15 $head; &.gold { color: var(--bng-ter-yellow-300); } }
  .meta { color: $muted; margin-top: 2px; }
  p { margin: 12px 0 0; line-height: 1.45; color: rgba(var(--bng-off-white-rgb), 0.82); }
  dl { display: grid; grid-template-columns: 1fr auto; gap: 5px 12px; margin: 16px 0 0; }
  dt { color: $muted; } dd { margin: 0; font-weight: 600; text-align: right; }
  .price { margin-top: auto; font: 800 italic 26px/1 $head; color: var(--bng-add-green-400); &.poor { color: var(--bng-add-red-400, #ff6b5e); }
    em { font: 400 14px/1 var(--fnt-defs); color: $muted; margin-left: 6px; } }
  /* the help: a sheet taped inside the lid */
  .idle { position: relative; margin: auto 0; display: grid; gap: 14px; padding: 26px 16px 18px; color: #1b1912; font-size: 14px; font-weight: 500;
    background: $paper; background-size: 384px 384px; box-shadow: 0 6px 14px rgba(0, 0, 0, 0.6), inset 0 0 30px rgba(70, 56, 30, 0.4); transform: rotate(-0.8deg);
    &::before { content: ""; position: absolute; left: 50%; top: -11px; width: 92px; height: 24px; margin-left: -46px; background: rgba(186, 176, 140, 0.55);
      box-shadow: 0 1px 3px rgba(0, 0, 0, 0.4); transform: rotate(1.6deg); } }
  kbd { font: 600 13px/1 var(--fnt-defs); color: #f3ecd6; background: #37332a; border-radius: 3px; padding: 3px 7px; box-shadow: 0 1px 0 rgba(0, 0, 0, 0.5); }
}

/* the numbers */
/* (pockets sewn on a strap) */
.bfi-slots { display: grid; grid-template-columns: repeat(8, 1fr); gap: 6px; margin: 12px 6px 6px 0; padding: 9px 8px; background: $lining; background-size: 384px 384px;
  border-top: 2px dashed $thread; border-bottom: 2px dashed $thread; box-shadow: 0 3px 8px rgba(0, 0, 0, 0.55); }
.slot { position: relative; height: 66px; border-radius: 3px; background-color: rgba(0, 0, 0, 0.3); background-image: linear-gradient(180deg, rgba(0, 0, 0, 0.55), rgba(255, 255, 255, 0.05));
  box-shadow: inset 0 0 0 1px rgba(255, 255, 255, 0.14), inset 0 4px 9px rgba(0, 0, 0, 0.65); cursor: grab;
  img { position: absolute; inset: 7px; width: calc(100% - 14px); height: calc(100% - 14px); object-fit: contain; pointer-events: none; }
  .bare { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; font-size: 12px; color: $muted; }
  &.none { cursor: default; .s { color: $muted; } }
  &.held { box-shadow: inset 0 -4px 0 $accent, inset 0 0 0 1px rgba(255, 255, 255, 0.3); }
  &.over { box-shadow: inset 0 0 0 2px $accent; }
  &:hover:not(.none) { background: rgba(255, 255, 255, 0.1); } }

.bfi-orders { display: flex; flex-wrap: wrap; align-items: center; gap: 6px 16px; margin: 0 0 8px; font-size: 14px;
  .order { display: flex; align-items: center; gap: 6px; font-weight: 600; img { width: 44px; height: 22px; object-fit: contain; }
    em { font-style: normal; font-weight: 400; color: $muted; } &.done { opacity: 0.4; } } }
.bfi-foot { padding: 6px 4px 0 0; .line { display: flex; align-items: center; gap: 10px; min-height: 36px; font-size: 14px; border-top: 1px solid $line;
  img { width: 30px; height: 26px; object-fit: contain; } } }

.bfi-btn { border: 0; padding: 7px 14px; font: 600 14px/1.1 var(--fnt-defs); color: $text; background: var(--bng-orange-500); cursor: pointer; white-space: nowrap;
  &:hover:not(:disabled) { background: var(--bng-orange-b400); } &:disabled { opacity: 0.35; cursor: default; }
  &.quiet { background: rgba(255, 255, 255, 0.09); &:hover:not(:disabled) { background: rgba(255, 255, 255, 0.2); } } }
.bfi-x { border: 0; width: 30px; height: 30px; margin-left: 8px; display: flex; align-items: center; justify-content: center; font-size: 16px; color: $text;
  background: rgba(255, 255, 255, 0.09); cursor: pointer; &:hover { background: var(--bng-orange-500); } }

.bfi-menu { position: fixed; z-index: 20; min-width: 210px; background: #1b1e1f $plate; background-size: 576px 576px; box-shadow: 0 0 0 1px rgba(255, 255, 255, 0.16), 0 12px 30px rgba(0, 0, 0, 0.6);
  .ttl { padding: 9px 14px 7px; font-size: 13px; color: $muted; }
  .act { display: block; width: 100%; border: 0; background: none; color: $text; text-align: left; padding: 11px 14px; font: 400 15px/1.1 var(--fnt-defs); cursor: pointer;
    &:hover { background: var(--bng-orange-500); } }
  .many { display: flex; align-items: center; gap: 8px; padding: 2px 12px 10px; border-bottom: 1px solid rgba(255, 255, 255, 0.1);
    button { width: 28px; height: 28px; border: 0; background: rgba(255, 255, 255, 0.1); color: $text; font: 600 18px/1 var(--fnt-defs); cursor: pointer; &:hover { background: var(--bng-orange-500); } }
    input { width: 96px; accent-color: var(--bng-orange-500); } b { min-width: 46px; text-align: right; font-size: 16px; } small { font-weight: 400; color: $muted; } } }
.bfi-ghost { position: fixed; z-index: 30; transform: translate(-50%, -50%); pointer-events: none; opacity: 0.92;
  img { width: 100%; height: 100%; object-fit: contain; filter: drop-shadow(0 8px 10px rgba(0, 0, 0, 0.7)); } }
.bfi-toast { position: absolute; left: 50%; bottom: 30px; transform: translateX(-50%); padding: 12px 22px; background: rgba(20, 22, 24, 0.98); font-weight: 600;
  box-shadow: 0 0 0 1px rgba(255, 255, 255, 0.14), 0 12px 30px rgba(0, 0, 0, 0.6); border-left: 4px solid $accent; }
</style>
