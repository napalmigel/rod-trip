// Rod Trip: the inventory, the phone, the parts catalogue and the first start's window, each a screen of its own (a route, ui/ui-vue/mods/README.md
// "Standalone routes"), opened by its key through beamngFishing_core.toggleMenu and togglePhone
// (lua/ge/extensions/beamngFishing/core.lua MENU_ROUTE, PHONE_ROUTE, BOOK_ROUTE).
import { useBridge } from "@/bridge"
import TackleBox from "./TackleBox.vue"
import Phone from "./Phone.vue"
import Book from "./Book.vue"
import Start from "./Start.vue"

const SOURCE = "beamngFishing.routes"
const routes = [
  {
    path: "/beamng-fishing",
    name: "beamngFishingMenu",
    component: TackleBox,
    meta: {
      topBar: { visible: false },     // (the game's bars would cover the box and lead out of it)
      infoBar: { visible: false },
      luaRoute: {
        title: "Backpack",
        backTarget: "play",
      },
    },
  },
  {
    path: "/beamng-fishing-phone",
    name: "beamngFishingPhone",
    component: Phone,
    meta: {
      topBar: { visible: false },
      infoBar: { visible: false },
      luaRoute: {
        title: "Phone",
        backTarget: "play",
      },
    },
  },
  {
    path: "/beamng-fishing-book",
    name: "beamngFishingBook",
    component: Book,
    meta: {
      topBar: { visible: false },
      infoBar: { visible: false },
      luaRoute: {
        title: "Parts catalogue",
        backTarget: "play",
      },
    },
  },
  {
    path: "/beamng-fishing-start",
    name: "beamngFishingStart",         // (first.lua ROUTE)
    component: Start,
    meta: {
      topBar: { visible: false },
      infoBar: { visible: false },
      luaRoute: {
        title: "How do you want to play?",
        backTarget: "play",
      },
    },
  },
]

function toLuaRoutes(records) {
  return records.map(r => ({ name: r.name, path: r.path, meta: r.meta }))
}

export async function onLoad() {
  const { lua } = useBridge()
  if (!window.bngRoutes || !lua.extensions.ui_router_routeManager) return
  window.bngRoutes.add([{ path: SOURCE, routes }])
  const result = await lua.extensions.ui_router_routeManager.registerModRoutes(SOURCE, toLuaRoutes(routes))
  if (!result?.success) {
    window.bngRoutes.remove([SOURCE])
    console.error("Rod Trip: could not register its screens", result?.errors)
  }
}

export async function onUnload() {
  const { lua } = useBridge()
  if (window.bngRoutes) window.bngRoutes.remove([SOURCE])
  if (lua.extensions.ui_router_routeManager) {
    await lua.extensions.ui_router_routeManager.unregisterModRoutes(SOURCE, { fallbackRoute: "play" })
  }
}
