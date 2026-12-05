<script setup>
import {
  computed,
  nextTick,
  onBeforeUnmount,
  onMounted,
  reactive,
  ref,
  watch,
} from 'vue'
import {
  MiuixArrowPreference,
  MiuixBottomSheet,
  MiuixButton,
  MiuixCard,
  MiuixDialog,
  MiuixDivider,
  MiuixIcon,
  MiuixIconButton,
  MiuixSmallTitle,
  MiuixSnackbarHost,
  MiuixSwitchPreference,
  dismissNewestSnackbar,
  setTheme,
  setThemeMode,
  showSnackbar,
  useTheme,
} from 'miuix-vue'
import {
  Copy,
  Delete,
  FavoritesFill,
  Info,
  Link,
  Lock,
  Notes,
  Refresh,
  Settings,
  Tune,
  Unlock,
} from 'miuix-vue/icons'
import iconUrl from './assets/mark.png'
import wechatQr from './assets/sponsor-wechat.png'
import alipayQr from './assets/sponsor-alipay.png'
import qqQr from './assets/sponsor-qq.png'
import {
  LANGUAGE_OPTIONS,
  detectSystemLanguage,
  isSupportedLang,
  translate,
} from './i18n'
import {
  STATUS_CMD,
  bridgeName,
  clearLog,
  demoReadStatus,
  exec,
  isDemo,
  isMMRL,
  mmrlDark,
  needsGrant,
  parseStatus,
  readLog,
  sealAll,
  setProtection,
} from './bridge'

const THEME_KEY = 'adbdisabler.theme'
const LANG_KEY = 'adbdisabler.lang'
const THEME_META_COLOR = { light: '#f7f7f7', dark: '#000000' }
const RING = 2 * Math.PI * 23

const { theme } = useTheme()

try {
  const saved = localStorage.getItem(THEME_KEY)
  if (saved === 'light' || saved === 'dark') setTheme(saved)
  else if (mmrlDark !== null) setTheme(mmrlDark ? 'dark' : 'light')
  else setThemeMode('system')
} catch {
  setThemeMode('system')
}

watch(theme, (value) => {
  const meta = document.querySelector('meta[name="theme-color"]')
  if (meta) meta.setAttribute('content', THEME_META_COLOR[value] ?? THEME_META_COLOR.light)
})

// ---------------------------------------------------------------------------
// Language
// ---------------------------------------------------------------------------

const langSheet = ref(false)
const langScrollEl = ref(null)
const systemLang = ref(detectSystemLanguage())

function readSavedLang() {
  try {
    const saved = localStorage.getItem(LANG_KEY)
    if (saved === 'auto') return 'auto'
    if (saved && isSupportedLang(saved)) return saved
  } catch {}
  return 'auto'
}

const langMode = ref(readSavedLang())
const activeLang = computed(() =>
  langMode.value === 'auto' ? systemLang.value : langMode.value,
)

function t(key, params) {
  return translate(activeLang.value, key, params)
}

// Native label of the effective locale, used by the "follow system" row.
const activeLangNative = computed(() => {
  const found = LANGUAGE_OPTIONS.find((option) => option.id === activeLang.value)
  return found?.native ?? activeLang.value
})

const languageOptions = computed(() =>
  LANGUAGE_OPTIONS.map((option) => ({
    id: option.id,
    title: option.id === 'auto' ? t('lang.auto') : option.native,
    code: option.id === 'auto' ? '' : option.id,
  })),
)

function toggleLangPanel() {
  dismissNewestSnackbar()
  langSheet.value = !langSheet.value
  nextTick(syncLangMask)
}

function syncLangMask() {
  const el = langScrollEl.value
  if (!el) return
  el.classList.toggle(
    'at-end',
    el.scrollTop + el.clientHeight >= el.scrollHeight - 2,
  )
}

function onDocClick(event) {
  if (!langSheet.value) return
  if (event.target instanceof Element && event.target.closest('.lang-wrap')) return
  langSheet.value = false
}

function setLanguage(id) {
  langMode.value = id === 'auto' || isSupportedLang(id) ? id : 'auto'
  try {
    localStorage.setItem(LANG_KEY, langMode.value)
  } catch {}
  langSheet.value = false
}

function onSystemLangChange() {
  systemLang.value = detectSystemLanguage()
}

function onGlobalKeydown(event) {
  if (event.key === 'Escape' && langSheet.value) langSheet.value = false
}

// The user can change the device language while the WebUI stays open.
if (typeof window !== 'undefined') {
  window.addEventListener('languagechange', onSystemLangChange)
}

watch(
  activeLang,
  (value) => {
    document.documentElement.setAttribute('lang', value)
  },
  { immediate: true },
)

const status = reactive({
  moddir: '',
  manager: '',
  version: '',
  name: '',
  adbEnabled: '',
  devSettings: '',
  persistDev: '',
  debuggable: '',
  adbSecure: '',
  oemAllowed: '',
  oemSupported: '',
  adbd: '',
  boot: '',
  usbConfig: '',
  model: '',
  modelAlt: '',
  android: '',
  sdk: '',
  disabled: '',
  service: '',
  resetprop: '',
  uid: '',
  lastRun: '',
})

const STATUS_MAP = {
  MODDIR: 'moddir',
  MANAGER: 'manager',
  VERSION: 'version',
  NAME: 'name',
  ADB_ENABLED: 'adbEnabled',
  DEV_SETTINGS: 'devSettings',
  PERSIST_DEV: 'persistDev',
  RO_DEBUGGABLE: 'debuggable',
  ADB_SECURE: 'adbSecure',
  OEM_ALLOWED: 'oemAllowed',
  OEM_SUPPORTED: 'oemSupported',
  ADBD: 'adbd',
  BOOT: 'boot',
  USB_CONFIG: 'usbConfig',
  MODEL: 'model',
  MODEL_ALT: 'modelAlt',
  ANDROID: 'android',
  SDK: 'sdk',
  DISABLED: 'disabled',
  SERVICE: 'service',
  RESETPROP: 'resetprop',
  UID: 'uid',
  LAST: 'lastRun',
}

function applyStatus(data) {
  for (const [key, prop] of Object.entries(STATUS_MAP)) {
    status[prop] = data[key] ?? ''
  }
}

const loading = ref(true)
const refreshing = ref(false)
const fatal = ref('')
const sealing = ref(false)
const nowTick = ref(Date.now())
const pending = reactive({})
const optimistic = reactive({})

async function refresh({ silent = false } = {}) {
  if (refreshing.value) return
  if (needsGrant) {
    loading.value = false
    return
  }
  refreshing.value = true
  if (!silent && !status.boot) loading.value = true

  try {
    if (isDemo) {
      applyStatus(await demoReadStatus())
    } else {
      const res = await exec(STATUS_CMD)
      if (res.code !== 0 && !res.out) {
        throw new Error(firstLine(res.err) || t('err.status', { code: res.code }))
      }
      applyStatus(parseStatus(res.out))
    }
    fatal.value = ''
  } catch (error) {
    fatal.value = error?.message || t('err.read')
  } finally {
    refreshing.value = false
    loading.value = false
    nowTick.value = Date.now()
  }
}

const devEffective = computed(() =>
  status.devSettings && status.devSettings !== 'null'
    ? status.devSettings
    : status.persistDev,
)

const adbState = computed(() => {
  if (!status.boot) return 'unknown'
  if (status.adbEnabled === '0' && status.adbd !== 'running') return 'ok'
  if (status.adbEnabled === '1' || status.adbd === 'running') return 'open'
  return 'unknown'
})

const devState = computed(() => {
  if (devEffective.value === '0') return 'ok'
  if (devEffective.value === '1') return 'open'
  return 'unknown'
})

const oemState = computed(() => {
  if (status.oemAllowed === '0' || status.oemSupported === '0') return 'ok'
  if (status.oemAllowed === '1') return 'open'
  return 'unknown'
})

const items = computed(() => [
  {
    key: 'adb',
    title: t('item.adb.title'),
    summary: t('item.adb.summary'),
    short: t('item.adb.short'),
    icon: Link,
    tone: 'blue',
    state: adbState.value,
  },
  {
    key: 'dev',
    title: t('item.dev.title'),
    summary: t('item.dev.summary'),
    short: t('item.dev.short'),
    icon: Settings,
    tone: 'violet',
    state: devState.value,
  },
  {
    key: 'oem',
    title: t('item.oem.title'),
    summary: t('item.oem.summary'),
    short: t('item.oem.short'),
    icon: Unlock,
    tone: 'orange',
    state: oemState.value,
  },
])

const sealedCount = computed(() => items.value.filter((item) => item.state === 'ok').length)

const hasUnknown = computed(() => items.value.some((item) => item.state === 'unknown'))

const posture = computed(() => {
  if (loading.value || hasUnknown.value) return 'unknown'
  if (sealedCount.value === 3) return 'ok'
  if (sealedCount.value === 2) return 'two'
  if (sealedCount.value === 0) return 'closed'
  return 'partial'
})

const headline = computed(() => {
  if (loading.value) return t('hero.reading')
  if (hasUnknown.value) return t('hero.headline.unknown')
  return t(`hero.headline.${sealedCount.value}`)
})

const subline = computed(() => {
  if (loading.value) return t('hero.sub.loading')
  if (hasUnknown.value) return t('hero.sub.unknown')
  return t(`hero.sub.${sealedCount.value}`)
})

const ringOffset = computed(() => RING * (1 - sealedCount.value / 3))

const busy = computed(
  () => sealing.value || Object.keys(pending).some((key) => pending[key]),
)

const moduleVersion = computed(() => status.version || '1.1.1')
const deviceModel = computed(
  () => status.model || status.modelAlt || t('diag.unknownDevice'),
)

const environmentText = computed(() => {
  if (isDemo) return t('env.demo')
  if (status.manager && status.manager !== 'Unknown') return status.manager
  return isMMRL ? 'MMRL' : bridgeName
})

const autoStartText = computed(() => {
  if (status.disabled === '1') return t('autostart.disabled')
  if (status.service === '0') return t('autostart.missing')
  return t('autostart.ok')
})

const lastRunText = computed(() => relativeTime(status.lastRun))

const diagnostics = computed(() => [
  [t('diag.env'), environmentText.value],
  [t('diag.api'), isDemo ? t('diag.demoApi') : isMMRL ? 'KernelSU API · MMRL' : 'KernelSU API'],
  [t('diag.uid'), status.uid || '—'],
  [t('diag.moddir'), status.moddir || '—'],
  [t('diag.version'), moduleVersion.value],
  [t('diag.autostart'), autoStartText.value],
  ['resetprop', status.resetprop || t('diag.notFound')],
  ['ro.debuggable', status.debuggable || '—'],
  ['ro.adb.secure', status.adbSecure || '—'],
  ['adb_enabled', status.adbEnabled || '—'],
  ['development_settings_enabled', status.devSettings || '—'],
  ['persist.sys.development_settings_enabled', status.persistDev || '—'],
  ['sys.oem_unlock_allowed', status.oemAllowed || '—'],
  ['ro.oem_unlock_supported', status.oemSupported || '—'],
  ['init.svc.adbd', status.adbd || '—'],
  ['sys.boot_completed', status.boot || '—'],
  ['persist.sys.usb.config', status.usbConfig || '—'],
  [t('diag.device'), `${deviceModel.value} · Android ${status.android || '—'} (SDK ${status.sdk || '—'})`],
  [t('diag.lastRun'), lastRunText.value],
])

const logSheet = ref(false)
const diagSheet = ref(false)
const sponsorOpen = ref(false)
const sponsorMethod = ref('wechat')
const heartPopping = ref(false)
const logText = ref('')
const logLoading = ref(false)
let heartTimer = null

const sponsorMethods = computed(() => [
  { id: 'wechat', label: t('sponsor.wechat'), hint: t('sponsor.wechatHint'), image: wechatQr },
  { id: 'alipay', label: t('sponsor.alipay'), hint: t('sponsor.alipayHint'), image: alipayQr },
  { id: 'qq', label: t('sponsor.qq'), hint: t('sponsor.qqHint'), image: qqQr },
])

const currentSponsor = computed(
  () =>
    sponsorMethods.value.find((method) => method.id === sponsorMethod.value) ??
    sponsorMethods.value[0],
)

const confirmState = reactive({
  open: false,
  title: '',
  summary: '',
  confirmText: '',
  danger: false,
  action: null,
})

function askConfirm(options) {
  dismissNewestSnackbar()
  Object.assign(confirmState, {
    open: true,
    title: '',
    summary: '',
    confirmText: t('confirm.ok'),
    danger: false,
    action: null,
    ...options,
  })
}

async function runConfirm() {
  const action = confirmState.action
  confirmState.open = false
  if (action) await action()
}

const stateText = (state) =>
  state === 'ok'
    ? t('state.ok')
    : state === 'open'
      ? t('state.open')
      : t('state.unknown')

const isChecked = (item) =>
  item.key in optimistic ? optimistic[item.key] : item.state === 'ok'

function onToggle(item, value) {
  if (pending[item.key] || busy.value) return

  if (!value) {
    askConfirm({
      title: t('confirm.disable.title', { name: item.title }),
      summary: t('confirm.disable.summary'),
      confirmText: t('confirm.disable.confirm'),
      danger: true,
      action: () => applyProtection(item.key, false),
    })
    return
  }
  applyProtection(item.key, true)
}

async function applyProtection(key, on) {
  const item = items.value.find((entry) => entry.key === key)
  if (!item) return

  pending[key] = true
  optimistic[key] = on

  try {
    const res = await setProtection(key, on)
    if (res.code !== 0) {
      throw new Error(firstLine(res.err) || `#${res.code}`)
    }
    showSnackbar({
      message:
        key === 'adb' && !on
          ? t('toast.adbOpen')
          : on
            ? t('toast.protected', { name: item.title })
            : t('toast.released', { name: item.title }),
      duration: 'short',
    })
  } catch (error) {
    showSnackbar({
      message: t('toast.fail', { name: item.title, msg: shortError(error) }),
      duration: 'long',
    })
  } finally {
    delete optimistic[key]
    pending[key] = false
    await delay(on ? 450 : 250)
    await refresh({ silent: true })
  }
}

async function sealNow() {
  if (busy.value) return
  sealing.value = true
  try {
    const res = await sealAll()
    if (res.code !== 0) throw new Error(firstLine(res.err) || `#${res.code}`)
    showSnackbar({ message: t('toast.sealOk'), duration: 'short' })
  } catch (error) {
    showSnackbar({ message: t('toast.sealFail', { msg: shortError(error) }), duration: 'long' })
  } finally {
    sealing.value = false
    await delay(600)
    await refresh({ silent: true })
  }
}

function openLog() {
  dismissNewestSnackbar()
  logSheet.value = true
  refreshLog()
}

function openDiag() {
  dismissNewestSnackbar()
  diagSheet.value = true
}

async function refreshLog() {
  logLoading.value = true
  try {
    const res = await readLog()
    logText.value = String(res.out ?? '').trimEnd() || t('sheet.log.empty')
  } catch (error) {
    logText.value = t('sheet.log.readFail', { msg: shortError(error) })
  } finally {
    logLoading.value = false
  }
}

function askClearLog() {
  askConfirm({
    title: t('confirm.clearLog.title'),
    summary: t('confirm.clearLog.summary'),
    confirmText: t('confirm.clearLog.confirm'),
    danger: true,
    action: async () => {
      const res = await clearLog()
      if (res.code !== 0) {
        showSnackbar({
          message: t('sheet.log.clearFail', { msg: firstLine(res.err) || res.code }),
          duration: 'long',
        })
        return
      }
      await refreshLog()
      showSnackbar({ message: t('sheet.log.cleared'), duration: 'short' })
    },
  })
}

async function copyLog() {
  const ok = await copyText(logText.value)
  showSnackbar({
    message: ok ? t('sheet.log.copied') : t('sheet.log.copyFail'),
    duration: 'short',
  })
}

async function copyDiag() {
  const text = diagnostics.value.map(([key, value]) => `${key}: ${value}`).join('\n')
  const ok = await copyText(text)
  showSnackbar({
    message: ok ? t('sheet.diag.copied') : t('sheet.log.copyFail'),
    duration: 'short',
  })
}

function pulseHeart() {
  heartPopping.value = false
  requestAnimationFrame(() => {
    heartPopping.value = true
    clearTimeout(heartTimer)
    heartTimer = setTimeout(() => {
      heartPopping.value = false
    }, 520)
  })
  try {
    navigator.vibrate?.(10)
  } catch {}
}

async function copyText(text) {
  try {
    if (navigator.clipboard && window.isSecureContext) {
      await navigator.clipboard.writeText(text)
      return true
    }
  } catch {}

  try {
    const area = document.createElement('textarea')
    area.value = text
    area.setAttribute('readonly', '')
    area.style.position = 'fixed'
    area.style.opacity = '0'
    document.body.appendChild(area)
    area.select()
    const ok = document.execCommand('copy')
    area.remove()
    return ok
  } catch {
    return false
  }
}

let themeTransitioning = false

async function applyTheme(next) {
  document.documentElement.classList.remove('m-theme-light')
  setTheme(next)
  try {
    localStorage.setItem(THEME_KEY, next)
  } catch {}
  await nextTick()
}

function themeOrigin(event) {
  const rect = event?.currentTarget?.getBoundingClientRect?.()
  const x = rect ? rect.left + rect.width / 2 : window.innerWidth - 44
  const y = rect ? rect.top + rect.height / 2 : 44
  const radius = Math.hypot(
    Math.max(x, window.innerWidth - x),
    Math.max(y, window.innerHeight - y),
  )
  return { x, y, radius }
}

function toggleTheme(event) {
  if (themeTransitioning) return
  const next = theme.value === 'dark' ? 'light' : 'dark'
  const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches

  if (reduceMotion) {
    applyTheme(next)
    return
  }

  const { x, y, radius } = themeOrigin(event)
  themeTransitioning = true

  if (typeof document.startViewTransition === 'function') {
    try {
      const transition = document.startViewTransition(() => applyTheme(next))
      transition.ready
        .then(() => {
          document.documentElement.animate(
            {
              clipPath: [
                `circle(0px at ${x}px ${y}px)`,
                `circle(${radius}px at ${x}px ${y}px)`,
              ],
            },
            {
              duration: 520,
              easing: 'cubic-bezier(0.22, 1, 0.36, 1)',
              pseudoElement: '::view-transition-new(root)',
            },
          )
        })
        .catch(() => {})
      transition.finished.finally(() => {
        themeTransitioning = false
      })
      return
    } catch {
      themeTransitioning = false
    }
  }

  animateThemeCircle(next, x, y, radius)
}

function animateThemeCircle(next, x, y, radius) {
  const overlay = document.createElement('div')
  overlay.className = 'theme-wipe'
  overlay.style.background = next === 'dark' ? '#000' : '#f7f7f7'
  overlay.style.clipPath = `circle(0px at ${x}px ${y}px)`
  document.body.appendChild(overlay)

  const animation = overlay.animate(
    [
      { clipPath: `circle(0px at ${x}px ${y}px)` },
      { clipPath: `circle(${radius}px at ${x}px ${y}px)` },
    ],
    { duration: 520, easing: 'cubic-bezier(0.22, 1, 0.36, 1)', fill: 'forwards' },
  )

  animation.finished
    .then(async () => {
      await applyTheme(next)
      overlay.classList.add('is-fading')
      window.setTimeout(() => {
        overlay.remove()
        themeTransitioning = false
      }, 240)
    })
    .catch(() => {
      overlay.remove()
      themeTransitioning = false
    })
}

function delay(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms))
}

function firstLine(text) {
  return String(text ?? '').split('\n').map((line) => line.trim()).find(Boolean) ?? ''
}

function shortError(error) {
  const message = firstLine(error?.message ?? error) || t('err.unknown')
  return message.length > 90 ? `${message.slice(0, 90)}…` : message
}

function relativeTime(epoch) {
  const seconds = Number(epoch)
  if (!seconds || Number.isNaN(seconds)) return t('diag.never')
  const then = new Date(seconds * 1000)
  const diff = (nowTick.value - then.getTime()) / 1000
  const pad = (value) => String(value).padStart(2, '0')

  if (diff < 60) return t('time.justNow')
  if (diff < 3600) return t('time.minutesAgo', { n: Math.floor(diff / 60) })
  if (diff < 86400) return t('time.hoursAgo', { n: Math.floor(diff / 3600) })
  return `${then.getMonth() + 1}/${then.getDate()} ${pad(then.getHours())}:${pad(then.getMinutes())}`
}

let timer = null
function onVisibility() {
  if (document.visibilityState === 'visible' && !busy.value) refresh({ silent: true })
}

onMounted(() => {
  refresh()
  timer = setInterval(() => {
    if (document.visibilityState === 'visible' && !busy.value) refresh({ silent: true })
  }, 20000)
  document.addEventListener('visibilitychange', onVisibility)
  document.addEventListener('keydown', onGlobalKeydown)
  document.addEventListener('click', onDocClick)
})

onBeforeUnmount(() => {
  if (timer) clearInterval(timer)
  if (heartTimer) clearTimeout(heartTimer)
  document.removeEventListener('visibilitychange', onVisibility)
  document.removeEventListener('keydown', onGlobalKeydown)
  document.removeEventListener('click', onDocClick)
  if (typeof window !== 'undefined') {
    window.removeEventListener('languagechange', onSystemLangChange)
  }
})
</script>

<template>
  <div class="app">
    <div class="shell">
      <header class="app-header reveal">
        <div class="brand-mark">
          <img :src="iconUrl" alt="" />
        </div>
        <div class="brand-text">
          <h1 class="brand-title">ADB Disabler</h1>
          <p class="brand-sub">{{ t('header.sub') }}</p>
        </div>
        <div class="header-actions">
          <MiuixIconButton
            :aria-label="t('a11y.refresh')"
            :class="{ 'is-spinning': refreshing }"
            @click="refresh()"
          >
            <MiuixIcon :icon="Refresh" :size="20" />
          </MiuixIconButton>
          <div class="lang-wrap">
            <MiuixIconButton
              :aria-label="t('a11y.language')"
              aria-haspopup="listbox"
              :aria-expanded="langSheet ? 'true' : 'false'"
              :class="{ 'is-accent': langMode !== 'auto', 'is-open': langSheet }"
              @click="toggleLangPanel"
            >
              <svg
                class="lang-glyph"
                viewBox="0 0 24 24"
                fill="none"
                stroke="currentColor"
                stroke-width="1.7"
                stroke-linecap="round"
                stroke-linejoin="round"
                aria-hidden="true"
              >
                <circle cx="12" cy="12" r="9" />
                <path
                  d="M3.2 12h17.6M12 3c2.4 2.7 3.6 5.7 3.6 9s-1.2 6.3-3.6 9c-2.4-2.7-3.6-5.7-3.6-9S9.6 5.7 12 3z"
                />
              </svg>
            </MiuixIconButton>
            <Transition name="lang-pop">
              <div
                v-if="langSheet"
                class="lang-pop"
                role="listbox"
                :aria-label="t('lang.title')"
              >
                <div class="lang-pop__title">{{ t('lang.title') }}</div>
                <div
                  ref="langScrollEl"
                  class="lang-scroll"
                  @scroll.passive="syncLangMask"
                >
                  <button
                    v-for="option in languageOptions"
                    :key="option.id"
                    class="lang-row"
                    type="button"
                    role="option"
                    :aria-selected="langMode === option.id ? 'true' : 'false'"
                    @click="setLanguage(option.id)"
                  >
                    <span class="lang-row__native">{{ option.title }}</span>
                    <span class="lang-row__code">{{ option.code }}</span>
                    <svg class="lang-row__check" viewBox="0 0 24 24" aria-hidden="true">
                      <path d="M5 12.5l4.5 4.5L19 7" />
                    </svg>
                  </button>
                </div>
              </div>
            </Transition>
          </div>
          <MiuixIconButton
            :aria-label="theme === 'dark' ? t('a11y.theme.light') : t('a11y.theme.dark')"
            @click="toggleTheme"
          >
            <span class="theme-toggle-icon">
              <svg
                class="theme-sun"
                viewBox="0 0 24 24"
                fill="none"
                stroke="currentColor"
                stroke-width="1.7"
                stroke-linecap="round"
                aria-hidden="true"
              >
                <circle cx="12" cy="12" r="4.1" />
                <path
                  d="M12 2.5v2.2M12 19.3v2.2M2.5 12h2.2M19.3 12h2.2M5.4 5.4l1.6 1.6M17 17l1.6 1.6M18.6 5.4 17 7M7 17l-1.6 1.6"
                />
              </svg>
              <svg
                class="theme-moon"
                viewBox="0 0 24 24"
                fill="none"
                stroke="currentColor"
                stroke-width="1.7"
                stroke-linecap="round"
                stroke-linejoin="round"
                aria-hidden="true"
              >
                <path d="M20.5 14.2A8.6 8.6 0 0 1 9.8 3.5a8.6 8.6 0 1 0 10.7 10.7Z" />
              </svg>
            </span>
          </MiuixIconButton>
        </div>
      </header>

      <MiuixCard v-if="isDemo" class="notice reveal">
        <div class="notice__row">
          <MiuixIcon :icon="Info" :size="18" />
          <div class="notice__copy">
            <b>{{ t('notice.demo.title') }}</b>
            <span>{{ t('notice.demo.text') }}</span>
          </div>
        </div>
      </MiuixCard>

      <MiuixCard v-if="needsGrant" class="notice notice--error reveal">
        <div class="notice__row">
          <MiuixIcon :icon="Info" :size="18" />
          <div class="notice__copy">
            <b>{{ t('notice.grant.title') }}</b>
            <span>{{ t('notice.grant.text') }}</span>
          </div>
        </div>
      </MiuixCard>

      <MiuixCard v-if="fatal" class="notice notice--error reveal">
        <div class="notice__row">
          <MiuixIcon :icon="Info" :size="18" />
          <div class="notice__copy">
            <b>{{ t('notice.fatal.title') }}</b>
            <span>{{ fatal }}</span>
          </div>
        </div>
      </MiuixCard>

      <MiuixCard
        v-if="!isDemo && !needsGrant && status.boot === '1' && !status.resetprop"
        class="notice notice--error reveal"
      >
        <div class="notice__row">
          <MiuixIcon :icon="Info" :size="18" />
          <div class="notice__copy">
            <b>{{ t('notice.resetprop.title') }}</b>
            <span>{{ t('notice.resetprop.text') }}</span>
          </div>
        </div>
      </MiuixCard>

      <MiuixCard
        v-if="!isDemo && !needsGrant && status.disabled === '1'"
        class="notice notice--error reveal"
      >
        <div class="notice__row">
          <MiuixIcon :icon="Info" :size="18" />
          <div class="notice__copy">
            <b>{{ t('notice.disabled.title') }}</b>
            <span>{{ t('notice.disabled.text') }}</span>
          </div>
        </div>
      </MiuixCard>

      <template v-if="!needsGrant">
      <MiuixCard class="hero reveal" :data-state="posture">
        <div class="hero__body">
          <div class="hero__badge">
            <MiuixIcon
              :icon="posture === 'ok' ? Lock : posture === 'unknown' ? Info : Unlock"
              :size="28"
            />
          </div>
          <div class="hero__copy">
            <span class="hero__eyebrow">
              <i class="live-dot"></i>
              {{ loading ? t('hero.reading') : 'SECURITY POSTURE' }}
            </span>
            <h2 class="hero__title">{{ headline }}</h2>
            <p class="hero__sub">{{ subline }}</p>
          </div>
          <div class="hero__ring">
            <svg viewBox="0 0 56 56" aria-hidden="true">
              <circle class="ring-track" cx="28" cy="28" r="23" />
              <circle
                class="ring-value"
                cx="28"
                cy="28"
                r="23"
                :style="{ strokeDasharray: RING, strokeDashoffset: ringOffset }"
              />
            </svg>
            <span class="hero__score">{{ sealedCount }}<em>/3</em></span>
          </div>
        </div>

        <div class="hero__leds">
          <div
            v-for="item in items"
            :key="item.key"
            class="led"
            :class="'is-' + item.state"
          >
            <span class="led__dot"></span>
            <span class="led__label">{{ item.short }}</span>
            <span class="led__value">{{ stateText(item.state) }}</span>
          </div>
        </div>

        <div class="hero__tape">BOOT-TIME ENFORCEMENT</div>
      </MiuixCard>

      <MiuixSmallTitle class="section-title">{{ t('section.protect') }}</MiuixSmallTitle>
      <MiuixCard class="list-card reveal">
        <template v-for="(item, index) in items" :key="item.key">
          <MiuixDivider v-if="index" class="row-divider" />
          <MiuixSwitchPreference
            :model-value="isChecked(item)"
            :title="item.title"
            :summary="item.summary"
            :disabled="!!pending[item.key] || busy"
            @update:model-value="onToggle(item, $event)"
          >
            <template #start>
              <span class="row-icon" :class="'tone-' + item.tone">
                <MiuixIcon :icon="item.icon" :size="18" />
              </span>
            </template>
            <template #end>
              <span v-if="pending[item.key]" class="row-pending">{{ t('row.pending') }}</span>
            </template>
          </MiuixSwitchPreference>
        </template>
      </MiuixCard>

      <MiuixSmallTitle class="section-title">{{ t('section.actions') }}</MiuixSmallTitle>
      <div class="button-stack reveal">
        <MiuixButton class="btn-xl btn-primary-xl" type="primary" :disabled="busy" @click="sealNow">
          <span class="btn-inner">
            <MiuixIcon :icon="sealing ? Refresh : Lock" :size="19" />
            <span>{{ sealing ? t('action.sealing') : t('action.seal') }}</span>
          </span>
        </MiuixButton>
      </div>

      <MiuixSmallTitle class="section-title">{{ t('section.module') }}</MiuixSmallTitle>
      <MiuixCard class="list-card reveal">
        <MiuixArrowPreference
          :title="t('row.log.title')"
          :summary="t('row.log.summary')"
          @click="openLog"
        >
          <template #start>
            <span class="row-icon tone-slate"><MiuixIcon :icon="Notes" :size="18" /></span>
          </template>
        </MiuixArrowPreference>
        <MiuixDivider class="row-divider" />
        <MiuixArrowPreference
          :title="t('row.diag.title')"
          :summary="t('row.diag.summary')"
          @click="openDiag"
        >
          <template #start>
            <span class="row-icon tone-slate"><MiuixIcon :icon="Tune" :size="18" /></span>
          </template>
        </MiuixArrowPreference>
      </MiuixCard>

      <footer class="footnote">
        <button class="sponsor-entry" type="button" @click="sponsorOpen = true">
          <MiuixIcon :icon="FavoritesFill" :size="16" />
          <span>{{ t('footer.sponsor') }}</span>
        </button>
        <p class="footnote__meta">ADB Disabler · GPL-3.0</p>
      </footer>
      </template>
    </div>

    <MiuixBottomSheet v-model="logSheet" :title="t('sheet.log.title')">
      <template #end-action>
        <MiuixIconButton :aria-label="t('sheet.log.refresh')" @click="refreshLog">
          <MiuixIcon :icon="Refresh" :size="19" />
        </MiuixIconButton>
      </template>
      <div class="sheet-body">
        <p class="sheet-hint">{{ t('sheet.log.hint') }}</p>
        <pre class="log-view">{{ logText }}</pre>
        <div class="sheet-actions">
          <MiuixButton class="sheet-btn" @click="copyLog">
            <span class="btn-inner">
              <MiuixIcon :icon="Copy" :size="17" />
              <span>{{ t('sheet.log.copy') }}</span>
            </span>
          </MiuixButton>
          <MiuixButton class="sheet-btn sheet-btn--danger" @click="askClearLog">
            <span class="btn-inner">
              <MiuixIcon :icon="Delete" :size="17" />
              <span>{{ t('sheet.log.clear') }}</span>
            </span>
          </MiuixButton>
        </div>
      </div>
    </MiuixBottomSheet>

    <MiuixBottomSheet v-model="diagSheet" :title="t('sheet.diag.title')">
      <template #end-action>
        <MiuixIconButton :aria-label="t('sheet.diag.copy')" @click="copyDiag">
          <MiuixIcon :icon="Copy" :size="19" />
        </MiuixIconButton>
      </template>
      <div class="sheet-body">
        <dl class="diag">
          <div v-for="row in diagnostics" :key="row[0]" class="diag__row">
            <dt>{{ row[0] }}</dt>
            <dd>{{ row[1] || '—' }}</dd>
          </div>
        </dl>
      </div>
    </MiuixBottomSheet>

    <MiuixDialog v-model="sponsorOpen" :title="t('sponsor.title')">
      <div class="sponsor-card">
        <div class="sponsor-head">
          <button
            class="sponsor-heart"
            :class="{ 'is-popping': heartPopping }"
            type="button"
            :aria-label="t('sponsor.title')"
            @click="pulseHeart"
          >
            <svg class="heart-ring heart-ring--1" viewBox="0 0 24 24" aria-hidden="true">
              <path
                d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"
              />
            </svg>
            <svg class="heart-ring heart-ring--2" viewBox="0 0 24 24" aria-hidden="true">
              <path
                d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"
              />
            </svg>
            <MiuixIcon :icon="FavoritesFill" :size="24" />
          </button>
          <p class="sponsor-lead">
            {{ t('sponsor.lead1') }}<br />
            {{ t('sponsor.lead2') }}<br />
            {{ t('sponsor.lead3') }}
          </p>
        </div>
        <div class="sponsor-methods">
          <button
            v-for="method in sponsorMethods"
            :key="method.id"
            class="sponsor-tab"
            :class="{ 'is-active': sponsorMethod === method.id }"
            type="button"
            @click="sponsorMethod = method.id"
          >
            {{ method.label }}
          </button>
        </div>
        <div class="sponsor-qr">
          <img
            :src="currentSponsor.image"
            :alt="t('sponsor.qrAlt', { name: currentSponsor.label })"
          />
        </div>
        <p class="sponsor-hint">{{ currentSponsor.hint }}</p>
        <MiuixButton class="sponsor-close" @click="sponsorOpen = false">
          {{ t('sponsor.close') }}
        </MiuixButton>
      </div>
    </MiuixDialog>

    <MiuixDialog
      v-model="confirmState.open"
      :title="confirmState.title"
      :summary="confirmState.summary"
    >
      <div class="dialog-actions">
        <MiuixButton class="dialog-btn" @click="confirmState.open = false">
          {{ t('confirm.cancel') }}
        </MiuixButton>
        <MiuixButton
          class="dialog-btn"
          :class="{ 'danger-fill': confirmState.danger }"
          type="primary"
          @click="runConfirm"
        >
          {{ confirmState.confirmText }}
        </MiuixButton>
      </div>
    </MiuixDialog>

    <MiuixSnackbarHost />
  </div>
</template>
