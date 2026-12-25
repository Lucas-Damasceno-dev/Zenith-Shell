-- Zenith Desktop Shell Framework — Arquivo de definições Luau (global `Zenith`)
-- Carregado por luau-lsp/luau-analyze: `just luau-check` (luau-lsp analyze --definitions=...).
-- Não é um módulo: não deve ser importado via Zenith.import.

type FlexDirection = "row" | "column" | "row_reverse" | "column_reverse"
type JustifyContent = "flex_start" | "center" | "flex_end" | "space_between" | "space_around" | "space_evenly"
type AlignItems = "flex_start" | "center" | "flex_end" | "stretch"
type CursorType = "default" | "pointer" | "text" | "grab" | "grabbing"

type PaddingSpec = number | {
    horizontal: number?,
    vertical: number?,
    left: number?,
    right: number?,
    top: number?,
    bottom: number?,
    x: number?,
    y: number?,
}

-- Raio por canto; atalhos top/bottom/left/right valem para os dois cantos do lado
type CornerRadii = {
    top_left: number?,
    top_right: number?,
    bottom_right: number?,
    bottom_left: number?,
    top: number?,
    bottom: number?,
    left: number?,
    right: number?,
}

type ShadowSpec = {
    color: string,
    blur: number,
    offset_x: number?,
    offset_y: number?,
    spread: number?,
}

type AutoHideMode = "none" | "hover" | "overlap" | "always"

type AutoHideConfig = {
    mode: AutoHideMode,
    reveal_delay_ms: number?,
    hide_delay_ms: number?,
    peek_size: number?,
    sensor_thickness: number?,
    on_visibility_change: ((visible: boolean) -> ())?,
}

type WindowLayer = "background" | "bottom" | "top" | "overlay"

type LayerShellAnchor = {
    top: boolean?,
    bottom: boolean?,
    left: boolean?,
    right: boolean?,
}

-- Metadados de layer-shell do overlay (lidos pelo engine em open_popup; sem eles: dropdown no canto superior direito)
type WindowProps = {
    id: string?,
    layer: WindowLayer?,
    exclusive_zone: number?,
    -- "top" | "bottom" | "left" | "right" combinados ("top right") ou "all"/"fill"; ou tabela por lado
    anchor: (string | LayerShellAnchor)?,
    -- Margens da layer surface em relação às bordas ancoradas (lidas pelo engine)
    margins: PaddingSpec?,
    -- Margem de layout do nó raiz (não posiciona a janela; prefira `margins`)
    margin: PaddingSpec?,
    width: number?,
    height: number?,
    auto_hide: AutoHideConfig?,
    keyboard: ("none" | "exclusive" | "on_demand")?,
    -- Id do TextInput que recebe foco (texto zerado) ao abrir
    focus: string?,
    -- Fecha sozinho após N ms (OSD); reabrir o mesmo overlay renova o prazo
    auto_close_ms: number?,
    -- Escala de toda a interface do overlay (0,5–2): superfície e caixas ampliadas após o layout
    ui_scale: number?,
    children: { any }?,
}

-- Entrada animada (mola ~250 ms) quando `key` muda entre renders: "fade" | "slide" (sobe 10 px)
type TransitionSpec = { key: any, kind: ("fade" | "slide")? }

type SpringSpec = {
    stiffness: number,
    damping: number,
    mass: number?,
    precision: number?,
}

type PointerEvent = {
    x: number,
    y: number,
    relative_x: number,
    relative_y: number,
    button: ("left" | "right" | "middle" | "none")?,
    timestamp: number,
}

type MagnificationSpec = {
    scale_max: number,
    radius: number,
    spring: SpringSpec?,
    on_scale_change: ((scale: number) -> ())?,
}

type BoxProps = {
    id: string?,
    width: (number | string)?,
    height: (number | string)?,
    direction: FlexDirection?,
    flex_direction: FlexDirection?,
    justify_content: JustifyContent?,
    align_items: AlignItems?,
    gap: number?,
    padding: PaddingSpec?,
    -- Margem (aceita negativa). Ignorada no nó raiz pelo layout.
    margin: PaddingSpec?,
    flex_grow: number?,
    flex_shrink: number?,
    -- 0 + flex_grow: colunas de mesma largura que não encolhem abaixo do conteúdo
    flex_basis: (number | string)?,
    -- 0 em item flex: encolhe abaixo do conteúdo (use com flex_basis = 0 em grades de colunas iguais)
    min_width: (number | string)?,
    -- 0 = pode encolher abaixo do conteúdo na coluna (lista rolável que ocupa o resto)
    min_height: (number | string)?,
    flex_wrap: ("nowrap" | "wrap")?,
    max_width: (number | string)?,
    background: string?,
    border_radius: (number | CornerRadii)?,
    border_width: number?,
    border_color: string?,
    -- Fundo/borda enquanto o cursor está sobre a caixa (o engine troca sem reavaliar Luau)
    hover_background: string?,
    hover_border_color: string?,
    -- Fundo enquanto o botão do mouse está pressionado
    pressed_background: string?,
    -- Risco especular de 1 px na borda superior interna (efeito vidro físico)
    inner_highlight: string?,
    shadow: ShadowSpec?,
    -- Gradiente linear ({ from, to, angle° }) ou radial ({ kind = "radial", from, to, cx, cy, radius });
    -- declare também `background` (fallback do renderer GLES)
    gradient: { from: string, to: string, angle: number?, kind: ("linear" | "radial")?, cx: number?, cy: number?, radius: number? }?,
    shader: string?,
    uniforms: { [string]: number }?,
    opacity: number?,
    scale: (number | any)?,
    cursor: CursorType?,
    magnification: MagnificationSpec?,
    auto_hide: AutoHideConfig?,
    on_click: ((() -> ()) | string)?,
    on_right_click: ((() -> ()) | string)?,
    on_middle_click: ((() -> ()) | string)?,
    on_scroll_up: ((() -> ()) | string)?,
    on_scroll_down: ((() -> ()) | string)?,
    tooltip: string?,
    overflow: ("visible" | "hidden" | "scroll")?,
    -- Container rolável: deslocamento preservado entre recargas por esta chave
    scroll_id: string?,
    -- Arrastar e soltar: caixa arrastável (id entregue ao alvo) e alvo (função recebe o id arrastado)
    drag_id: string?,
    on_drop: (((draggedId: string) -> ()) | string)?,
    transition: (TransitionSpec | "fade" | "slide")?,
    -- Posição/tamanho seguem uma mola (~250 ms) quando o layout muda; exige `id` estável
    animate: boolean?,
    transition_key: any?,
    on_pointer_enter: ((event: PointerEvent?) -> ())?,
    on_pointer_leave: ((event: PointerEvent?) -> ())?,
    on_pointer_move: ((event: PointerEvent) -> ())?,
    children: { any }?,
}

type TextProps = {
    id: string?,
    text: string | any,
    color: string?,
    font_size: number?,
    font_weight: ("thin" | "extralight" | "light" | "normal" | "regular" | "medium" | "semibold" | "bold" | "extrabold" | "black")?,
    font_family: string?,
    line_height: number?,
    letter_spacing: number?,
    opacity: number?,
    max_width: number?,
    truncate: boolean?,
    -- Quebra linhas na largura do pai (altura medida pelo engine)
    wrap: boolean?,
    -- Largura mínima = largura medida deste modelo ("100%", "00:00"): número dinâmico não empurra o layout
    width_template: string?,
}

type ImageProps = {
    id: string?,
    src: string,
    width: number,
    height: number,
    opacity: number?,
    border_radius: number?,
    object_fit: ("fill" | "cover" | "contain")?,
}

type ShaderProps = {
    id: string?,
    fragment: string,
    vertex: string?,
    width: (number | string)?,
    height: (number | string)?,
    uniforms: { [string]: (number | { number }) }?,
    textures: { [string]: string }?,
    border_radius: number?,
    opacity: number?,
    sdf_primitive: ("rounded_box" | "circle" | "drop_shadow" | "frosted_glass")?,
}

type TextInputProps = {
    id: string?,
    placeholder: string?,
    text: string | any,
    color: string?,
    font_size: number?,
    active: boolean?,
    -- Senha: exibe •, on_submit recebe o texto real, copiar/recortar bloqueados
    secret: boolean?,
    -- Cor do anel de foco e da seleção (use Theme.primary); alfa 0 esconde só o anel, quando o
    -- container já sinaliza o foco. Padrão: violeta do engine
    accent_color: string?,
    on_change: ((newText: string) -> ())?,
    on_submit: ((submittedText: string) -> ())?,
}

type SliderProps = {
    id: string?,
    min: number?,
    max: number?,
    value: number?,
    track_height: number?,
    thumb_radius: number?,
    track_color: string?,
    active_track_color: string?,
    thumb_color: string?,
    on_change: ((newValue: number) -> ())?,
}

type SwitchProps = {
    id: string?,
    checked: boolean?,
    active_color: string?,
    inactive_color: string?,
    thumb_color: string?,
    on_toggle: ((checked: boolean) -> ())?,
}

type VirtualListProps = {
    id: string?,
    items: { any },
    item_height: number,
    visible_height: number,
    scroll_offset: number?,
    render_item: (item: any, index: number) -> any,
}

type ThemeTokens = {
    background: string,
    surface: string,
    surface_variant: string?,
    surface_container: string?,
    surface_container_high: string?,
    surface_container_highest: string?,
    surface_container_low: string?,
    primary: string,
    primary_container: string?,
    secondary: string?,
    tertiary: string?,
    on_surface: string?,
    on_surface_variant: string?,
    on_primary: string?,
    on_secondary: string?,
    on_tertiary: string?,
    text: string?,
    text_muted: string?,
    error: string,
    border: string?,
    outline: string?,
    outline_variant: string?,
    base00: string?,
    base01: string?,
    base02: string?,
    base03: string?,
    base04: string?,
    base05: string?,
    base06: string?,
    base07: string?,
    base08: string?,
    base09: string?,
    base0a: string?,
    base0b: string?,
    base0c: string?,
    base0d: string?,
    base0e: string?,
    base0f: string?,
    red: string?,
    peach: string?,
    yellow: string?,
    green: string?,
    teal: string?,
    blue: string?,
    mauve: string?,
    lavender: string?,
}

type Signal<T> = {
    get: () -> T,
    set: (newValue: T) -> (),
}

type ProcessResult = {
    stdout: string,
    stderr: string,
    code: number,
}

type TrayItem = {
    id: string,
    title: string,
    icon: string,
    icon_name: string?,
    icon_path: string?,
    item_is_menu: boolean?,
    service: string,
    action: string?,
    context_action: string?,
    secondary_action: string?,
}

type BrightnessSnapshot = {
    percent: number,
    current: number,
    max: number,
    device: string,
}

type WeatherHourly = {
    time: string,
    temp: number,
    icon: string,
    rain: string,
}

type WeatherDaily = {
    day: string,
    min: number,
    max: number,
    icon: string,
    precip_prob: number?,
}

type MediaSnapshot = {
    playing: boolean?,
    is_available: boolean?,
    player_name: string?,
    status: string?,
    title: string,
    artist: string,
    album: string?,
    art_url: string?,
    length: number?,
    position: number?,
}

type WeatherSnapshot = {
    temp: number,
    condition: string,
    icon: string,
    city: string,
    feels_like: number?,
    humidity: number?,
    wind_kmh: number?,
    wind_dir: string?,
    uv: number?,
    pressure: number?,
    sunrise: string?,
    sunset: string?,
    hourly: { WeatherHourly }?,
    daily: { WeatherDaily }?,
}

type IdleState = {
    is_idle: boolean,
    idle: boolean,
}

type GpuSnapshot = {
    available: boolean,
    name: string,
    percent: number,
    vram_used_mb: number,
    vram_total_mb: number,
    temp: number?,
}

type NetStatsSnapshot = {
    rx_kbps: number,
    tx_kbps: number,
    rx_history: { number },
    tx_history: { number },
}

type Promise<T> = {
    -- Luau não aceita recursão de tipo com parâmetro diferente (Promise<U> dentro de Promise<T>)
    andThen: (self: Promise<T>, onFulfilled: ((value: T) -> any)?, onRejected: ((error: any) -> any)?) -> any,
    catch: (self: Promise<T>, onRejected: (error: any) -> any) -> any,
    finally: (self: Promise<T>, onFinally: () -> ()) -> Promise<T>,
}

type ToplevelState = {
    active: boolean,
    minimized: boolean,
    maximized: boolean,
    fullscreen: boolean,
}

type ToplevelHandle = {
    id: string,
    title: string,
    app_id: string,
    workspace: number?,
    state: ToplevelState,
    thumbnail_uri: string?,
    thumbnail_texture_id: number?,
}

type CanvasWidget = {
    id: string,
    x: number,
    y: number,
    width: number,
    height: number,
    pinned: boolean?,
    render: () -> any,
}

type ZenithStatic = {
    Box: (props: BoxProps) -> any,
    Text: (props: TextProps) -> any,
    Image: (props: ImageProps) -> any,
    TextInput: (props: TextInputProps) -> any,
    Shader: (props: ShaderProps) -> any,
    Slider: (props: SliderProps) -> any,
    Switch: (props: SwitchProps) -> any,
    VirtualList: (props: VirtualListProps) -> any,
    Window: (props: WindowProps) -> any,
    CanvasWidget: (props: CanvasWidget) -> any,
    
    -- "dark" | "light" escolhe a variante do Matugen (colors.json traz as duas); sem argumento = `default`
    Theme: (variant: ("dark" | "light")?) -> ThemeTokens,
    Spring: (from: number, to: number, stiffness: number?, damping: number?) -> any,
    hex: (color: string, alpha: number?) -> any,
    import: (modulePath: string) -> any,
    
    signal: <T>(initial: T) -> (Signal<T>, (newValue: T) -> ()),
    Signal: <T>(initial: T) -> Signal<T>,
    effect: (callback: () -> ()) -> (),
    Effect: (callback: () -> ()) -> (),
    batch: (callback: () -> ()) -> (),
    Batch: (callback: () -> ()) -> (),
    
    Signals: {
        Time: () -> string,
        Date: () -> string,
        Cpu: () -> string,
        Memory: () -> string,
        ActiveWindow: () -> string,
        Brightness: () -> string,
        Idle: () -> boolean,
        IsIdle: () -> boolean,
        is_idle: () -> boolean,
        idle: () -> boolean,
        time: () -> string,
        date: () -> string,
        cpu: () -> string,
        memory: () -> string,
        active_window: () -> string,
        brightness: () -> string,
    },
    
    Promise: {
        new: <T>(executor: (resolve: (value: T) -> (), reject: (error: any) -> ()) -> ()) -> Promise<T>,
        resolve: <T>(value: T) -> Promise<T>,
        reject: <T>(error: any) -> Promise<T>,
        all: <T>(promises: { Promise<T> }) -> Promise<{ T }>,
    },
    Storage: {
        get: (key: string, defaultValue: any?) -> any,
        get_default: (key: string) -> any,
        set: (key: string, value: any) -> (),
        has: (key: string) -> boolean,
        remove: (key: string) -> (),
        delete: (key: string) -> (),
        clear: () -> (),
        all: () -> { [string]: any },
        -- Árvore do que difere do config.json (overrides de runtime), sem a seção `ui`
        overrides: () -> { [string]: any },
        sync_to_config: () -> (),
        reload_from_config: () -> (),
        -- Perfis nomeados em $XDG_STATE_HOME/zenith/profiles: (ok, erro?)
        save_profile: (name: string) -> (boolean, string?),
        load_profile: (name: string) -> (boolean, string?),
        delete_profile: (name: string) -> (boolean, string?),
        list_profiles: () -> { string },
    },
    spawn: (command: string, args: { string }?, timeout_ms: number?) -> Promise<ProcessResult>,
    delay: (ms: number) -> Promise<nil>,
    exec: (command: string, args: { string }?) -> Promise<ProcessResult>,
    dispatch: (dispatcher: string, argument: string | number) -> (),
    set_brightness: (percent: number) -> (),
    set_idle: (idle: boolean) -> (),
    get_search_query: () -> string,
    set_search_query: (query: string) -> (),
    get_selected_index: () -> number,
    set_selected_index: (index: number) -> (),
    lock_pass_len: () -> number,
    get_lock_password_len: () -> number,
    lock_pass_display: () -> string,
    is_locked_out: () -> boolean,
    lockout_remaining_secs: () -> number,
    close: () -> (),
    action: (action: string) -> (),
    reload_popup: (id: string?) -> (),
    user: () -> string,
    User: () -> string,
    host: () -> string,
    hostname: () -> string,
    env: (key: string) -> string?,
    file_exists: (path: string) -> boolean,
    
    Services: {
        -- System Tray (StatusNotifierItem)
        Tray: () -> { TrayItem },
        tray: () -> { TrayItem },
        TrayActivate: (service: string) -> (),
        tray_activate: (service: string) -> (),
        TrayContextMenu: (service: string) -> (),
        tray_context_menu: (service: string) -> (),
        TraySecondaryActivate: (service: string) -> (),
        tray_secondary_activate: (service: string) -> (),
        TrayScroll: (service: string, delta: number, orientation: string?) -> (),
        tray_scroll: (service: string, delta: number, orientation: string?) -> (),

        -- Display Brightness (Sysfs Backlight)
        Brightness: () -> BrightnessSnapshot,
        brightness: () -> BrightnessSnapshot,
        SetBrightness: (percent: number) -> (),
        set_brightness: (percent: number) -> (),
        InvalidateBrightnessCache: () -> (),
        invalidate_brightness_cache: () -> (),
        RefreshBrightness: () -> (),
        refresh_brightness: () -> (),
        StepBrightness: (delta: number) -> number,
        step_brightness: (delta: number) -> number,
        AdjustBrightness: (delta: number) -> number,
        adjust_brightness: (delta: number) -> number,

        -- Idle State
        Idle: () -> IdleState,
        idle: () -> IdleState,
        IsIdle: () -> boolean,
        is_idle: () -> boolean,
        SetIdle: (idle: boolean) -> (),
        set_idle: (idle: boolean) -> (),

        -- Workspaces & Windows
        Workspaces: () -> { active: number, workspaces: { { id: number, name: string, active: boolean, urgent: boolean, windows: number } } },
        workspaces: () -> { active: number, workspaces: { { id: number, name: string, active: boolean, urgent: boolean, windows: number } } },
        ActiveWindow: () -> { title: string, class: string, address: string },
        active_window: () -> { title: string, class: string, address: string },
        Clients: () -> { { address: string, title: string, class: string, workspace: number, focused: boolean } },
        clients: () -> { { address: string, title: string, class: string, workspace: number, focused: boolean } },
        FocusWindow: (address: string) -> (),
        focus_window: (address: string) -> (),
        HyprlandGaps: () -> { inner: number, outer: number, gaps_in: number?, gaps_out: number? },
        hyprland_gaps: () -> { inner: number, outer: number, gaps_in: number?, gaps_out: number? },

        -- Wayland Foreign Toplevel Management (zwlr_foreign_toplevel_management_v1)
        Toplevels: () -> { ToplevelHandle },
        toplevels: () -> { ToplevelHandle },
        ToplevelActivate: (id: string) -> (),
        toplevel_activate: (id: string) -> (),
        ToplevelClose: (id: string) -> (),
        toplevel_close: (id: string) -> (),
        ToplevelSetMinimized: (id: string, minimized: boolean) -> (),
        toplevel_set_minimized: (id: string, minimized: boolean) -> (),
        ToplevelSetMaximized: (id: string, maximized: boolean) -> (),
        toplevel_set_maximized: (id: string, maximized: boolean) -> (),

        -- Network & Connectivity
        Network: () -> { connected: boolean, type: string, ssid: string, ip: string, signal: number },
        network: () -> { connected: boolean, type: string, ssid: string, ip: string, signal: number },
        NetStats: () -> NetStatsSnapshot,
        net_stats: () -> NetStatsSnapshot,
        WifiScan: () -> { { ssid: string, signal: number, security: string, in_use: boolean } },
        wifi_scan: () -> { { ssid: string, signal: number, security: string, in_use: boolean } },
        -- nmcli por argumentos (sem shell) em segundo plano; resultado chega como notificação
        ConnectWifi: (ssid: string, password: string?) -> (),
        connect_wifi: (ssid: string, password: string?) -> (),
        -- Rádio Wi-Fi ligado; nil sem rádio detectável
        WifiEnabled: () -> boolean?,
        wifi_enabled: () -> boolean?,
        SetWifiEnabled: (enabled: boolean) -> (),
        set_wifi_enabled: (enabled: boolean) -> (),
        Bluetooth: () -> { powered: boolean, connected: boolean, device_name: string?, devices: { { mac: string, name: string, connected: boolean, battery: number } }? },
        bluetooth: () -> { powered: boolean, connected: boolean, device_name: string?, devices: { { mac: string, name: string, connected: boolean, battery: number } }? },

        -- Audio & Media
        Audio: () -> { volume: number, muted: boolean, default_sink: string },
        audio: () -> { volume: number, muted: boolean, default_sink: string },
        SetVolume: (percent: number) -> (),
        set_volume: (percent: number) -> (),
        ToggleMute: () -> (),
        toggle_mute: () -> (),
        AudioSinks: () -> { { id: number, name: string, is_default: boolean } },
        audio_sinks: () -> { { id: number, name: string, is_default: boolean } },
        SetAudioSink: (id: number) -> (),
        set_audio_sink: (id: number) -> (),
        Spectrum: (bars: number?) -> { number },
        spectrum: (bars: number?) -> { number },
        Media: () -> { playing: boolean, title: string, artist: string, art_url: string?, is_available: boolean?, player_name: string?, status: string?, album: string?, length: number? },
        media: () -> { playing: boolean, title: string, artist: string, art_url: string?, is_available: boolean?, player_name: string?, status: string?, album: string?, length: number? },
        MediaPosition: () -> number?,
        media_position: () -> number?,
        MediaControl: (action: string) -> (),
        media_control: (action: string) -> (),
        -- Posição absoluta em segundos (MPRIS SetPosition; sem trackid, Seek relativo)
        MediaSeek: (seconds: number) -> (),
        media_seek: (seconds: number) -> (),

        -- Ações nativas (BlueZ / NetworkManager / PipeWire) — substituem bluetoothctl/nmcli/wpctl/pactl
        BluetoothScan: (seconds: number?) -> Promise<{ { mac: string, name: string, paired: boolean } }>,
        bluetooth_scan: (seconds: number?) -> Promise<{ { mac: string, name: string, paired: boolean } }>,
        BluetoothPair: (mac: string) -> Promise<nil>,
        bluetooth_pair: (mac: string) -> Promise<nil>,
        BluetoothRemove: (mac: string) -> Promise<nil>,
        bluetooth_remove: (mac: string) -> Promise<nil>,
        WifiDisconnect: (id: string) -> Promise<nil>,
        wifi_disconnect: (id: string) -> Promise<nil>,
        WifiForget: (id: string) -> Promise<nil>,
        wifi_forget: (id: string) -> Promise<nil>,
        WifiRescan: () -> Promise<nil>,
        wifi_rescan: () -> Promise<nil>,
        WifiGetPassword: (ssid: string) -> Promise<string>,
        wifi_get_password: (ssid: string) -> Promise<string>,
        ConnectHiddenWifi: (ssid: string, password: string?) -> (),
        connect_hidden_wifi: (ssid: string, password: string?) -> (),
        AudioSource: () -> { volume: number, muted: boolean, available: boolean },
        audio_source: () -> { volume: number, muted: boolean, available: boolean },
        SetSourceVolume: (percent: number) -> (),
        set_source_volume: (percent: number) -> (),
        ToggleSourceMute: () -> (),
        toggle_source_mute: () -> (),
        AudioStreams: () -> { { id: number, name: string, volume: number, muted: boolean } },
        audio_streams: () -> { { id: number, name: string, volume: number, muted: boolean } },
        SetStreamVolume: (id: number, percent: number) -> (),
        set_stream_volume: (id: number, percent: number) -> (),
        ToggleStreamMute: (id: number) -> (),
        toggle_stream_mute: (id: number) -> (),
        -- Opção do Hyprland em runtime ("animations:enabled", "false"); true = aplicada
        HyprKeyword: (key: string, value: string) -> boolean,
        hypr_keyword: (key: string, value: string) -> boolean,
        -- Lê valor atual de uma opção do Hyprland via socket ("general:gaps_in"); nil fora do Hyprland
        HyprGetOption: (key: string) -> any?,
        hypr_get_option: (key: string) -> any?,
        -- Persiste tabela { ["general:gaps_in"] = "4", ... } em ~/.config/hypr/zenith-overrides.lua
        HyprSaveOverrides: (entries: { [string]: string }) -> (boolean, string?),
        hypr_save_overrides: (entries: { [string]: string }) -> (boolean, string?),
        -- True se ~/.config/hypr/hyprland.lua já referencia zenith-overrides.lua
        HyprOverridesWired: () -> boolean,
        hypr_overrides_wired: () -> boolean,
        -- Recarrega a configuração do Hyprland via socket ("reload")
        HyprReload: () -> boolean,
        hypr_reload: () -> boolean,
        -- Compositor Wayland ativo ("hyprland" | "niri" | "sway" | "wayland")
        Compositor: () -> { kind: string, name: string, supports_hypr_config: boolean },
        compositor: () -> { kind: string, name: string, supports_hypr_config: boolean },
        -- Distribuição Linux (/etc/os-release) e metadados NixOS
        Distro: () -> { id: string, name: string, version: string, is_nixos: boolean, generation: string, nixos_config_path: string },
        distro: () -> { id: string, name: string, version: string, is_nixos: boolean, generation: string, nixos_config_path: string },
        -- Catálogos nativos em Rust (substituem spawns de python3/hyprctl/gio)
        ScanWallpapers: (dir: string?, limit: number?) -> Promise<{ current: string, count: number, items: { { path: string, thumb: string, title: string, name: string, favorite: boolean, category: string, current: boolean, is_video: boolean, size: number } } }?>,
        scan_wallpapers: (dir: string?, limit: number?) -> Promise<{ current: string, count: number, items: { { path: string, thumb: string, title: string, name: string, favorite: boolean, category: string, current: boolean, is_video: boolean, size: number } } }?>,
        RecentFiles: (query: string?, limit: number?) -> Promise<{ string }?>,
        recent_files: (query: string?, limit: number?) -> Promise<{ string }?>,
        RecentProjects: (query: string?, limit: number?) -> Promise<{ string }?>,
        recent_projects: (query: string?, limit: number?) -> Promise<{ string }?>,
        TrashCount: () -> Promise<number?>,
        trash_count: () -> Promise<number?>,
        DominantColor: (src: string) -> Promise<string?>,
        dominant_color: (src: string) -> Promise<string?>,
        HyprKeybinds: () -> Promise<string?>,
        hypr_keybinds: () -> Promise<string?>,
        -- Ações nativas USB (UDisks2 D-Bus), lixeira e calendário (substituem udisksctl/gio/bash)
        UsbMount: (dev: string) -> Promise<string?>,
        usb_mount: (dev: string) -> Promise<string?>,
        UsbUnmount: (dev: string) -> Promise<nil>,
        usb_unmount: (dev: string) -> Promise<nil>,
        UsbPowerOff: (dev: string) -> Promise<nil>,
        usb_power_off: (dev: string) -> Promise<nil>,
        EmptyTrash: () -> Promise<number?>,
        empty_trash: () -> Promise<number?>,
        CalendarEvents: () -> Promise<{ { title: string, date: string, hour: string? } }?>,
        calendar_events: () -> Promise<{ { title: string, date: string, hour: string? } }?>,

        -- Hardware & Battery
        Battery: () -> { percentage: number, charging: boolean, time_remaining: string? },
        battery: () -> { percentage: number, charging: boolean, time_remaining: string? },
        Cpu: () -> { usage_percent: number, cores: number, model: string, temp: number? },
        cpu: () -> { usage_percent: number, cores: number, model: string, temp: number? },
        Gpu: () -> GpuSnapshot,
        gpu: () -> GpuSnapshot,
        Memory: () -> { total_mb: number, used_mb: number, free_mb: number, percent: number },
        memory: () -> { total_mb: number, used_mb: number, free_mb: number, percent: number },
        Disk: () -> { total_gb: number, used_gb: number, free_gb: number, percent: number },
        disk: () -> { total_gb: number, used_gb: number, free_gb: number, percent: number },
        Usb: () -> { { name: string, device: string, size: string, mounted: boolean, mount_point: string? } },
        usb: () -> { { name: string, device: string, size: string, mounted: boolean, mount_point: string? } },

        -- Screen & Outputs
        Screen: () -> { width: number, height: number, scale: number },
        screen: () -> { width: number, height: number, scale: number },
        Outputs: () -> { { name: string, width: number, height: number, refresh_rate: number, focused: boolean, x: number?, y: number?, scale: number? } },
        outputs: () -> { { name: string, width: number, height: number, refresh_rate: number, focused: boolean, x: number?, y: number?, scale: number? } },

        -- Notifications
        Notifications: () -> { { id: number, app_name: string, summary: string, body: string, urgency: number } },
        notifications: () -> { { id: number, app_name: string, summary: string, body: string, urgency: number } },
        NotificationClose: (id: number) -> (),
        notification_close: (id: number) -> (),
        NotificationClear: () -> (),
        notification_clear: () -> (),
        NotificationHistory: () -> { { id: number, app_name: string, summary: string, body: string, urgency: number, time: string } },
        notification_history: () -> { { id: number, app_name: string, summary: string, body: string, urgency: number, time: string } },
        IsDND: () -> boolean,
        is_dnd: () -> boolean,
        ToggleDND: () -> boolean,
        toggle_dnd: () -> boolean,
        ClearNotificationHistory: () -> (),
        clear_notification_history: () -> (),

        -- Launcher & Execution
        Launcher: (query: string, limit: number?) -> { { name: string, exec: string, icon: string, description: string, score: number, actions: { { id: string, name: string, exec: string, icon: string } }? } },
        launcher: (query: string, limit: number?) -> { { name: string, exec: string, icon: string, description: string, score: number, actions: { { id: string, name: string, exec: string, icon: string } }? } },
        Launch: (exec: string) -> (),
        launch: (exec: string) -> (),

        -- Power Management
        PowerProfile: () -> string,
        power_profile: () -> string,
        SetPowerProfile: (profile: string) -> (),
        set_power_profile: (profile: string) -> (),
        Suspend: () -> (),
        suspend: () -> (),
        Reboot: () -> (),
        reboot: () -> (),
        PowerOff: () -> (),
        power_off: () -> (),

        -- Date & Time & Weather
        time: () -> (string, string),
        date: () -> { year: number, month: number, day: number, weekday: number },
        Weather: () -> WeatherSnapshot,
        weather: () -> WeatherSnapshot,
        RefreshWeather: () -> (),
        refresh_weather: () -> (),

        -- Recording & Graphics
        IsRecording: () -> boolean,
        is_recording: () -> boolean,
        ToggleRecording: () -> (),
        toggle_recording: () -> (),
        RenderSvg: (svg: string, width: number, height: number) -> string,
        render_svg: (svg: string, width: number, height: number) -> string,
        RenderSvgFile: (path: string, width: number, height: number) -> string,
        render_svg_file: (path: string, width: number, height: number) -> string,

        -- Timer
        Timer: {
            every: (intervalMs: number, callback: () -> ()) -> (),
            after: (delayMs: number, callback: () -> ()) -> (),
        },
    },
}

declare Zenith: ZenithStatic
