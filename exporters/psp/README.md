# OneShot WME — PSP-3000

Начало работы над оптимизацией: [точка входа для исполнителя](AGENTS.md).

## Сборка CSO для ARK-5

Для цели `psp` нужны PSPDEV с `libvorbisfile`, `libvorbis` и `libogg`,
комплектный V, Python 3 с Pillow и `maxcso`.
Из каталога `vostaker` запустите `make psp`.
`make psp-check` проверяет зависимости без сборки. Пути к инструментам
можно переопределить через `PSPDEV` и `MAXCSO`.

Образ UMD собирает `exporters/psp/runtime/make_umd_iso.py`: он пишет
записи каталогов в формате CD-ROM XA, как это делает UMDGen. Без
14-байтного расширения XA в конце каждой записи прошивка PSP не
находит файлы на диске и выдаёт ошибку 80010002, хотя PPSSPP такой
образ читает.

`make psp` запускает `runtime/prepare_textures.py` и помещает подготовленные
ресурсы в `exporters/psp/build/umd/content/`. Конвертер уменьшает крупные
XNB-текстуры до упаковки. Для обычных изображений он учитывает размер
экрана, а для тайлов и спрайтов использует целочисленное уменьшение
и сохраняет исходные координаты для рендерера. Атласы шрифтов и маски
переходов копируются без изменений. Исходный `game/content/` не меняется.

Скопируйте `exporters/psp/dist/ISO/OneShot-PSP.cso` в папку `ISO/` в корне
карты памяти. Подготовленные игровые ресурсы уже внутри CSO.
Для PSP-3000 в ARK-5 оставьте **Extra RAM → Auto**: параметр `MEMSIZE=1`
в `PARAM.SFO` уже запрашивает нужный объём. Если игра завершится с
ошибкой памяти, повторите запуск с **Extra RAM → MAX**.
Обычная версия автоматически сохраняет прогресс в `PSP/SAVEDATA/OSHT00001/`.
При обновлении скопируйте только CSO: при первом запуске игра сама перенесёт старое сохранение. Журнал загрузки — `PSP/OneShot/boot.log`.

Тестовые сборки находятся в `exporters/psp/build/`: `make psp-profile` — в `build/profile/`,
`make psp-benchmark` — в `build/benchmark/`, `make psp SLOT_TEST=1` — в `build/single-slot/`.
Для разового эксперимента укажите `BUILD=build/<имя>`; его CSO останется рядом с промежуточными файлами.
Проверенный [комплект для теста двери](build/candidate-single-slot/OneShot-Single-Slot-PSP.zip) хранится отдельно от пересборок.

### Забрать логи по USB без кардридера

На PSP можно поставить PSPLINK и забирать CSV/логи прямо на PC. Готовая
PSP-сторона лежит в `exporters/psp/tools/psplink/`, инструкция —
в [её README](tools/psplink/README.md). Коротко, из каталога `vostaker`:

```sh
export PSPDEV="$HOME/pspdev"
make psp-psplink PSP_MOUNT=/media/$USER/PSP   # один раз
make psp-pull                                  # логи в results/hardware/<дата>/
make psp-shell                                 # интерактивный шелл PSPLINK
```

`make psp-pull` забирает `perf-*.csv`, `boot.log` и `render-probe.log`.
Шаблон и каталог переопределяются:

```sh
make psp-pull PSP_PULL_PATTERN='*' PSP_PULL_DEST=/tmp/psp-logs
```

Скрипт `tools/psp_pull.py` проверен с поддельным `pspsh`; на физической
PSP-3000 с ARK-5 передача ещё не проверялась (`не измерено`). USB-кабель
не заменяет аппаратный baseline: профиль и release всё равно снимаются
отдельными прогонами на одинаковых частотах.

Для обычной установки homebrew есть `make -C exporters/psp memory-stick`
из каталога `vostaker`: он собирает `exporters/psp/build/PSP/GAME/OneShot`
с `EBOOT.PBP` и ресурсами. Прежняя цель `memory-stick-image` собирает
эту же установку в образ FAT32 и требует `dosfstools` и `mtools`.

Обе сборки содержат логотип и фон для XMB, а также 12-секундный фрагмент
The Prophecy. Начало фрагмента — 0:06 игрового воспроизведения (50% скорости
исходника с соответствующим понижением тона). `prophecy-xmb.at3` — ATRAC3+
44,1 кГц, стерео, 320 кбит/с с петлёй `smpl`: XMB воспроизводит ATRAC3+
только в контейнере WAVE_FORMAT_EXTENSIBLE с GUID Sony, а суммарный размер
SND0 и ICON1 не должен превышать 500 КБ (25 секунд). Готовый поток лежит
рядом с Makefile, потому что кодировщик ATRAC3+ не входит в PSPDEV;
перекодировать его можно через `atracdenc-py`:

```sh
ffmpeg -i ../../../game/gamedata/music/Phosphor_dark.ogg \
    -af 'asetrate=22050,aresample=44100,atrim=start=6:end=18,asetpts=PTS-STARTPTS,volume=-2dB,afade=t=out:st=11.94:d=0.06' \
    -c:a pcm_s16le prophecy-xmb.wav
python -m atracdenc_py convert prophecy-xmb.wav prophecy-xmb.at3 \
    --bitrate 320 --wholeloop --overwrite
```

Звук WALM встроен отдельно. Игровая музыка Ogg Vorbis и эффекты WAV
читаются порциями и смешиваются в отдельном потоке PSP с запасом
декодирования около 190 мс, чтобы чтения с UMD не прерывали вывод.

## Просмотр стартовой комнаты

Нужен [PSPDEV v20261101](https://github.com/pspdev/pspdev/releases/tag/v20261101).
На этой машине SDK находится в `/tmp/opencode/psp-sdk/pspdev`. Если его
`bin/` уже в `PATH`, переменную `PSPDEV` можно опустить. Для просмотра
также нужны Python 3 и комплектный V. Из корня проекта:

```sh
make -C vostaker/exporters/psp PSPDEV=/tmp/opencode/psp-sdk/pspdev preview
ln -s "$(realpath game)" vostaker/exporters/psp/build/preview/game
ppsspp vostaker/exporters/psp/build/preview/EBOOT.PBP
```

Ссылку `game` для PPSSPP нужно создать только один раз. На карту памяти
следует скопировать `EBOOT.PBP` и сами оригинальные каталоги
`game/gamedata/` и `game/content/` рядом с ним, в `PSP/GAME/OneShot/`.
В PPSSPP выберите **Система → Модель PSP → PSP-2000/3000**.

Камера движется крестовиной и аналоговым стиком; **Start** закрывает
просмотр. `preview.log` рядом с EBOOT содержит результат чтения
оригинальных TMX, TSX, событий и XNB, данные первого кадра и действия
контроллера. Для воспроизведения проверки с исходными ресурсами
двиньте камеру крестовиной вправо, стиком вниз, нажмите **Start** и
проверьте лог:

```sh
python3 vostaker/exporters/psp/tests/verify_preview.py \
    vostaker/exporters/psp/build/preview/preview.log
```

V-ядро и XNB-декодер берутся из исходных файлов проекта. Ресурсы
`map2` читаются на PSP и используют несжатые XNB. Сборка вызывает
оригинальный V-парсер карты и формирует изображение через PSP GU.
ОЗУ в `preview.log` — свободная память пользовательского раздела
после выделения 16 МиБ под кучу программы; это не остаток кучи.

## Проверка рендерера

```sh
make -C vostaker/exporters/psp PSPDEV=/путь/к/pspdev probe
```

Для проверки оригинального тайлового атласа используйте `probe-assets`:

```sh
make -C vostaker/exporters/psp PSPDEV=/путь/к/pspdev probe-assets
```

Эта цель использует комплектный V, хостовый C-компилятор и `libarchive`
через `pkg-config`. Можно переопределить `V`, `HOST_CC` и `GAME`; пути
интерпретируются относительно `vostaker/exporters/psp/`. По умолчанию
`GAME` указывает на `game/` в корне проекта. Декодер XNB берётся из
GNU/Linux-экспортёра при сборке. Полученный `start.rgba` нужен только
для диагностики.

В режиме **PSP-2000/3000** откройте:

```sh
ppsspp vostaker/exporters/psp/build/probe/EBOOT.PBP
```

Программа завершится сама и запишет `composition.log` рядом с EBOOT.
Полная проверка `probe-assets` требует `start.rgba` рядом с EBOOT
и подтверждается тремя строками `PASS`:

```text
PASS composition: target isolation, blending, readback, presentation, snapshot
PASS thin texture page and 2000 draws in one frame
PASS atlas: original 128x600 texture across the 512-pixel page boundary
```

Первая строка лога содержит доступную память после запуска программы.
В PPSSPP 1.20.4 с Vulkan и OpenGL ES, в режиме `PSP-2000/3000` и с
`MEMSIZE=1`, проба прошла с примерно 53,4 МиБ свободной пользовательской
памяти. Режим PSP-1000 отклоняется с `FAIL expanded memory unavailable`.
Реальная PSP пока не проверялась.
