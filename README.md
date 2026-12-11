// oneshot-port — RenderWare-style port of OneShot to PS2 / PS3 / X360 / Linux.
//
// Architecture:
//   core/            — platform-agnostic kernel. Owns data formats (gamedata),
//                      scene graph, tilemap logic, and abstract interfaces
//                      (Renderer / Audio / Input / Fs). No OS calls live here.
//   exporters/<tgt>/ — one exporter per hardware target. Each implements the
//                      core interfaces against real APIs and links a main().
//                      linux_sdl2 is the dev/reference target; ps2/ps3/x360
//                      are stubbed (cross-toolchains wired in later).
//   tools/           — data tooling (gamedata inspection/packing).
//
// Language: V (compiler bundled at v_linux/v, prebuilt `v` + `vnew`).
// Data: read game/gamedata directly (TMX maps, oneshot_*.json metadata, PNG).

#default_module_type := 'executable'

pub const (
	game_data_rel = 'game/gamedata'
)

## Linux

Сборка: `make all`. В архиве сохранён комплектный компилятор V 0.5.2 для Linux x86_64 (`v_linux/v/vnew`). Нужны C-компилятор, системный Boehm GC и
`pkg-config`-пакеты `sdl2` (от 2.0.18), `openal`, `sndfile`, `libarchive`
и `libwebpdemux`.

Для Ubuntu / Debian:

```sh
sudo apt install build-essential pkg-config libsdl2-dev libopenal-dev libsndfile1-dev libarchive-dev libwebp-dev libgc-dev
chmod +x v_linux/v/v v_linux/v/vnew v_linux/v/thirdparty/tcc/tcc.exe
make all
```

В архиве нет каталога `game/`: перед запуском скопируйте имеющиеся
оригинальные игровые ресурсы в `game/gamedata/` и `game/content/`.
Профиль сохранений не входит в архив. Все исправления, присутствующие
в переданных исходниках, сохранены; повторно применять патчи не нужно.
Консольные экспортёры пока содержат заготовки, а не готовые сборки.

```sh
SDL_VIDEODRIVER=wayland ./oneshot-linux
HEADLESS=1 ./oneshot-linux
HEADLESS=1 ./oneshot-linux --map 12
make test-load test-linux
```

Запуск: заставка WALM → BIOS → рабочий стол.
Сплэш TWM занимает весь экран и раскрывает рабочий стол.
На новом профиле пройди обучение.
Открой OneShot двойным кликом.
Повтор обучения и упражнения с файлами — в папке «Помощь».
Заставка хранится в `game/content/intro/` (WebP и WAV).
Для сборки и запуска `ffmpeg` не нужен.
Титул и игра рисуются в окне OneShot в пропорциях 4:3.
Клавиша F разворачивает окно OneShot внутри TWM.
Режим масштабирования выбирается в настройках игры.
Выбери `Start`, подтверждай диалоги клавишей Enter и пройди ввод имени.
Стрелки — движение, Enter или Z — взаимодействие, S — инвентарь.
При наличии сохранения OneShot сразу открывает `INIT` для продолжения.

Свой профиль порт хранит в `$XDG_CONFIG_HOME/OneShotWME-port`
или `~/.config/OneShotWME-port`. Для чтения другого профиля:
`./oneshot-linux --save-dir /путь/к/OneShotWME`.
Этот режим не пишет в указанный каталог. Совместимость с сейвами
оригинального релиза ещё не проверена.

Игровой код находится в `core/gamescript/`, Linux-экспортёр — в `exporters/linux_sdl2/`.
Шрифты выбираются по языку из оригинальных XNB в `game/content/`.

`--map <id>` открывает карту напрямую для диагностики. В этом режиме
музыку можно выбрать вручную: `--music '30 Factory.ogg'`.
