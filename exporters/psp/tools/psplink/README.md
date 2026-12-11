# PSPLINK для снятия логов по USB

Этот каталог содержит PSP-сторону PSPLINK, чтобы не искать и не собирать
её отдельно. Она нужна для `make psp-pull` и `make psp-shell`: игры пишут
CSV и логи в `ms0:/PSP/SAVEDATA/OSHT00001/`, а PC забирает их по USB без
кардридера.

## Что внутри

| Файл | Назначение |
| --- | --- |
| `EBOOT.PBP` | Запуск PSPLINK из XMB (PSP-3000, `MEMSIZE=1`) |
| `psplink.prx` | Основной модуль PSPLINK |
| `usbhostfs.prx` | Драйвер USB HostFS |
| `psplink_user.prx` | Пользовательский модуль (не включён по умолчанию) |
| `psplink.ini` | Конфигурация, `pluser=0` |

Сборка: [pspdev/psplinkusb](https://github.com/pspdev/psplinkusb),
коммит `609e014`, версия 3.2.1, pspdev GCC 15.2, `_PSP_FW_VERSION=600`.
Контрольные суммы — в `SHA256SUMS`.

## Установка на PSP

1. Подключите карту памяти к PC или смонтируйте её.
2. Установите файлы из этого каталога:

   ```sh
   make psp-psplink PSP_MOUNT=/media/$USER/PSP
   ```

   Либо скопируйте `EBOOT.PBP`, `psplink.prx`, `usbhostfs.prx`,
   `psplink_user.prx` и `psplink.ini` в `PSP/GAME/PSPLINK/` вручную.

3. На PSP запустите **PSPLINK** из XMB. Появится синий экран PSPLINK.
4. Подключите USB-кабель к PC. На Linux нужны права на USB-устройство
   Sony (`054c:01c9`). Правило из PSPDEV:

   ```sh
   sudo cp /path/to/pspdev/share/psplinkusb/50-psplink.rules /etc/udev/rules.d/
   sudo udevadm control --reload-rules
   sudo udevadm trigger
   ```

   После этого переподключите кабель.

## Забрать логи

Из каталога `vostaker/`:

```sh
export PSPDEV="$HOME/pspdev"
make psp-pull
```

По умолчанию забираются `perf-*.csv`, `boot.log` и `render-probe.log`
в `exporters/psp/results/hardware/<дата-время>/`. Можно выбрать шаблон
и каталог:

```sh
make psp-pull PSP_PULL_PATTERN='*' PSP_PULL_DEST=/tmp/psp-logs
```

Если карта памяти не нужна, а хочется просто шелл PSPLINK:

```sh
make psp-shell
```

В шелле доступны `ls ms0:/...`, `cp`, `rm`, `cat`, `disasm`, `dump` и
другие команды PSPLINK. `host0:/` в этой сессии указывает на временный
каталог на PC; путь печатается при запуске.

## Ограничения

- PSPLINK даёт полный доступ к консоли. Используйте только на своей PSP.
- `usbhostfs_pc` и `pspsh` должны быть из того же PSPDEV, что и сборка.
  Скрипт ищет их в `PATH`, затем в `$PSPDEV/bin`.
- На ARK-5 запускайте именно `EBOOT.PBP` из XMB. Если PSPLINK не
  загружается, проверьте, что в ARK не включён конфликтующий
  kernel-плагин, и что установлены все три файла `.prx`.
- Это инструмент для логов, а не для измерения FPS. Во время снятия
  baseline USB-кабель можно оставить: PSPLINK почти не влияет на игру,
  но профиль и release всё равно сравниваются отдельными прогонами.
