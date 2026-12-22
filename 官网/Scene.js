import * as T from 'three'
import { RoundedBoxGeometry } from './Vendor/RoundedBoxGeometry.js'

const canvas = document.querySelector('.viewer canvas')
const holder = canvas.parentElement
// Keep the transparent product render in place until WebGL has drawn a frame.
const context = canvas.getContext('webgl2', { alpha:true, antialias:true, preserveDrawingBuffer:true })
if (context) mountScene()

function mountScene() {
  const renderer = new T.WebGLRenderer({ canvas, context })
  renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2))
  renderer.shadowMap.enabled = true
  renderer.shadowMap.type = T.PCFSoftShadowMap
  const scene = new T.Scene()
  const camera = new T.OrthographicCamera(-4, 4, 3, -3, .1, 60)
  camera.position.set(0, 0, 15)
  const model = new T.Group()
  scene.add(model, new T.HemisphereLight(0xfffaff, 0x96a0be, 1.74))
  const studio = (x, y, z, color, strength) => {
    const light = new T.DirectionalLight(color, strength)
    light.position.set(x, y, z)
    scene.add(light)
    return light
  }
  const key = studio(-4, 7, 6, 0xfff2df, 2.1)
  key.castShadow = true
  Object.assign(key.shadow.camera, { left:-5, right:5, top:5, bottom:-5, near:.5, far:23 })
  key.shadow.mapSize.set(1024, 1024)
  key.shadow.normalBias = .017
  key.shadow.bias = -.00018
  studio(4, 2, 4, 0xc6eaff, .84)
  studio(2, 3, -5, 0xc9dfff, 3.5)

  const pi = Math.PI
  const ink = 0x152338, pearl = 0xfffdf2, metal = 0xaabbcd
  const paint = new Map()
  function mesh(parent, geometry, color, x, y, z) {
    if (!paint.has(color)) {
      const chrome = color === metal
      paint.set(color, new T.MeshStandardMaterial({
        color, metalness:chrome ? .54 : .08, roughness:chrome ? .27 : .39
      }))
    }
    const part = new T.Mesh(geometry, paint.get(color))
    part.position.set(x, y, z)
    part.castShadow = part.receiveShadow = true
    parent.add(part)
    return part
  }
  function group(parent, x, y, z) {
    const part = new T.Group()
    parent.add(part)
    part.position.set(x, y, z)
    return part
  }
  function box(parent, c, x, y, z, w, h, d, r = .055) {
    return mesh(parent, new RoundedBoxGeometry(w, h, d, 3, r), c, x, y, z)
  }
  function disk(parent, c, x, y, z, radius, depth) {
    const part = mesh(parent, new T.CylinderGeometry(radius, radius, depth, 56), c, x, y, z)
    part.rotation.x = pi / 2
    return part
  }
  function cable(parent, c, radius, points) {
    const path = new T.CatmullRomCurve3(points.map(p => new T.Vector3(...p)))
    return mesh(parent, new T.TubeGeometry(path, 56, radius, 12), c, 0, 0, 0)
  }
  function plate(parent, color, x, y, z, points, depth, bevel = .04) {
    const outline = new T.Shape(points.map(v => new T.Vector2(...v)))
    const geometry = new T.ExtrudeGeometry(outline, {
      depth, bevelThickness:bevel, bevelSize:bevel, bevelSegments:4
    })
    return mesh(parent, geometry, color, x, y, z)
  }

  // One repository fans out to synchronisation, opening a workspace and building a package.
  const pitch = .19, yaw = -.34, roll = -.074, view = 3.94
  const blue = 0x365be8, navy = 0x193788, azure = 0x68caff
  const leaf = 0x10c59b, gold = 0xffb433, kraft = 0xf79344
  const hub = group(model, -1.86, .01, .06)
  const keycap = group(hub, 0, 0, 0)
  keycap.rotation.z = pi/4
  box(keycap, navy, 0, 0, -.24, 2.54, 2.54, .82, .29)
  box(keycap, azure, 0, 0, -.08, 2.54, 2.54, .4, .19)
  box(keycap, blue, 0, 0, .26, 2.56, 2.56, .77, .25)
  for (let i=-1; i<=1; i++) {
    box(keycap, navy, 1.278, i*.25, .28, .026, .128, .23, .039)
  }
  // Raised nodes and a continuous branch on the launcher.
  box(hub, pearl, -.375, 0, .72, .154, 1.52, .14)
  cable(hub, pearl, .081, [[-.36,-.52,.72],[-.19,-.2,.72],[.42,.1,.72],[.49,.53,.72]])
  for (const [x,y] of [[-.375,-.71],[-.375,.71],[.49,.55]]) {
    disk(hub, pearl, x,y,.731,.254,.211)
    disk(hub, blue, x,y,.825,.118,.047)
  }

  const sync = group(model, 1.64, 2.36, 0)
  disk(sync, 0x0c7569, 0,0,-.084,.904,.558)
  disk(sync, leaf, 0,0,.133,.915,.302)
  mesh(sync, new T.TorusGeometry(.86,.057,12,64),leaf,0,0,.268)
  for (const angle of [0,pi]) {
    const arrow = group(sync, 0,0,.321)
    arrow.rotation.z = angle-.283
    mesh(arrow, new T.TorusGeometry(.474,.069,12,36,2.312), pearl,0,0,0).rotation.z=.229
    plate(arrow,pearl,.465,.094,-.052,[[-.181,.039],[.171,.039],[0,-.207]],.106,.016)
      .rotation.z=.22
  }

  const folder = group(model, 2.06, .079, 0)
  const tab = [[-1.14,-.764],[-1.14,.75],[-.24,.75],[.031,.51],[1.14,.51],[1.14,-.764]]
  plate(folder, 0xe78621, 0,0,-.375,tab,.202,.064)
  box(folder, 0x89c5fc, .019,.051,-.064,2.087,1.233,.145)
  box(folder, pearl, .069,.04,.067,1.995,1.266,.114)
  const cover = group(folder, 0,-.697,.086)
  cover.rotation.x = .351
  box(cover, gold, 0,.577,0,2.446,1.376,.255,.123)
  for (const side of [-1,1]) {
    for (const step of [-1,1]) {
      box(cover,navy,.44*side,.568+.119*step,.154,.422,.117,.081)
        .rotation.z = -side*step*.742
    }
  }
  box(cover,navy,0,.568,.154,.119,.76,.08).rotation.z = -.346

  const parcel = group(model, 1.612, -2.195, 0)
  const pack = group(parcel, 0,0,0)
  pack.rotation.set(.123, -.222, .035)
  box(pack, kraft,0,0,0,1.917,1.42,1.447,.103)
  box(pack, 0xffac5f,0,.548,0,1.95,.39,1.484,.067)
  box(pack, 0xffdc94,0,.749,0,.436,.039,1.463)
  box(pack, 0xffdc94,0,.477,.739,.436,.569,.052)
  box(pack, pearl, -.432,-.309,.731,.755,.453,.035)
  for (let i=0; i<7; i++) {
    box(pack,ink,-.693+i*.086,-.309,.756,i%3===0 ? .064 : .032,.29,.028)
  }
  for (const z of [-.178,.178]) {
    box(pack,0x94400e,.964,-.111,z,.035,.421,.078)
    mesh(pack,new T.ConeGeometry(.123,.18,4),0x94400e,.961,.169,z)
  }

  // A signal travels along the selected branch. The endpoint remains raised until deselected.
  const routes = [sync,folder,parcel].map((end,i) => {
    const y = end.position.y, z = -.33
    const pipe = cable(model, navy, .131, [[-1.75,0,z],[-.69,y*.075,z],[.15,y*.858,z],[.82,y,z],[end.position.x,y,z]])
    disk(model,metal,end.position.x,y,z+.214,.215,.572)
    pipe.material = pipe.material.clone()
    const bead = mesh(model, new T.SphereGeometry(.221,32,18), [leaf,gold,kraft][i], 0,0,0)
    return { end, pipe, bead }
  })
  const selectedGroup = event => event.detail
  function select(index) {
    const start = routes.map(({end})=>end.position.z / .42)
    return progress => routes.forEach(({end,pipe,bead},i) => {
      const active = i===index
      const amount = T.MathUtils.lerp(start[i], active ? 1 : 0, progress)
      end.position.z = amount * .42
      end.scale.setScalar(1+.092*amount)
      const path = pipe.geometry.parameters.path
      path.getPointAt(active ? .369+.166*progress : .472, bead.position)
      bead.position.z += .089
      pipe.material.color.setHex(navy).lerp(bead.material.color, amount)
    })
  }
  select(-1)(1)

  let rx = 0, ry = 0, drag = null, animation = 0, lost = false
  const reduced = matchMedia('(prefers-reduced-motion: reduce)')
  function draw() {
    if (lost) return
    model.rotation.set(pitch + rx, yaw + ry, roll, 'YXZ')
    renderer.render(scene, camera)
  }
  function layout() {
    const { width, height } = canvas.getBoundingClientRect()
    if (!width || !height) return
    const aspect = width / height
    const radius = Math.max(view, view * 1.2 / aspect)
    Object.assign(camera, { left:-radius*aspect, right:radius*aspect, top:radius-.19, bottom:-radius-.19 })
    camera.updateProjectionMatrix()
    renderer.setSize(width, height, false)
    draw()
  }

  // Animate only the transition between two states. No idle render loop.
  let finish
  function settle() {
    cancelAnimationFrame(animation)
    if (finish) finish(1)
    finish = null
    draw()
  }
  function animate(duration, update) {
    settle()
    finish = update
    if (reduced.matches || document.hidden || lost) return settle()
    const start = performance.now()
    const tick = now => {
      const f = Math.max(0, (now-start) / duration)
      if (f >= 1) return settle()
      update(1 - (1-f)**3)
      draw()
      animation = requestAnimationFrame(tick)
    }
    animation = requestAnimationFrame(tick)
  }
  let selected = -1
  document.addEventListener('select-group', event => {
    const choice = selectedGroup(event)
    if (choice === selected) return
    selected = choice
    settle()
    animate(430, select(choice))
  })
  canvas.onpointerdown = event => {
    settle()
    drag = [event.clientX, event.clientY, rx, ry]
    canvas.setPointerCapture(event.pointerId)
  }
  canvas.onpointermove = event => {
    if (!drag) return
    ry = drag[3] + (event.clientX-drag[0])*.012
    rx = T.MathUtils.clamp(drag[2] + (event.clientY-drag[1])*.012, -1, 1)
    draw()
  }
  canvas.onpointerup = canvas.onpointercancel = canvas.onlostpointercapture = () => { drag = null }
  const reset = () => { settle(); rx = ry = 0; draw() }
  holder.querySelector('.restore').onclick = reset
  canvas.onkeydown = event => {
    if (event.key === 'Home') {
      event.preventDefault()
      reset()
    } else if (event.key === 'ArrowLeft' || event.key === 'ArrowRight') {
      event.preventDefault()
      settle()
      ry += event.key === 'ArrowLeft' ? -.3 : .3
      draw()
    }
  }
  canvas.addEventListener('webglcontextlost', event => {
    event.preventDefault()
    lost = true
    settle()
    holder.classList.remove('live')
  })
  canvas.addEventListener('webglcontextrestored', () => {
    lost = false
    layout()
    holder.classList.add('live')
  })
  reduced.addEventListener('change', settle)
  document.addEventListener('visibilitychange', () => { if (document.hidden) settle() })
  new ResizeObserver(layout).observe(canvas)
  if (!reduced.matches) ry = -.48
  layout()
  holder.classList.add('live')
  animate(780, progress => { ry = -.48 * (1-progress) })
}
