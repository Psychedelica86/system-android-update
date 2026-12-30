# SAU - System Android Update v2.4

Перенос обновлений системных приложений из /data/app в /system
через TWRP, без монтирования system из Android.

## Установка
1. Установить SAU-v2.4.zip как модуль Magisk, перезагрузиться.
2. Поставить Termux и Termux:Widget.
3. В Termux выполнить ОДНУ команду (ставит ярлык меню):
   su -c 'mkdir -p /data/data/com.termux/files/home/.shortcuts; cp /data/adb/modules/system-android-update/sau-ui.sh /data/data/com.termux/files/home/.shortcuts/SAU.sh; chown -R $(stat -c %u:%g /data/data/com.termux/files/home) /data/data/com.termux/files/home/.shortcuts; chmod 700 /data/data/com.termux/files/home/.shortcuts/SAU.sh'
4. Добавить виджет Termux:Widget SAU на рабочий стол.
   Или запускать вручную: bash ~/.shortcuts/SAU.sh

Меню: 1 Scan, 2 Select, 3 Prepare, 4 Apply (TWRP),
5 Finish, 6 Status, 7 Rollback, 8 Backups, 0 Exit.
На Magisk 28+ кнопка Action показывает статус и эту инструкцию.
На старых Magisk кнопки нет, это нормально, меню в Termux.

## Команды
- sh sau.sh scan      найти кандидатов (обновление новее системной версии)
- sh sau.sh prepare   собрать payload с проверкой APK и места
- sh sau.sh apply     бэкап + мост в TWRP + перезагрузка
- sh sau.sh verify    проверить версии в /system после TWRP
- sh sau.sh finalize  удалить копию из /data (pm uninstall)
- sh sau.sh rollback [backup_dir]  вернуть старую версию из бэкапа
- sh sau.sh purge-backups [all|NAME...]  удалить бэкапы, освободить место в /data
- sh sau.sh status    устройство, фаза, план, место
- sh sau.sh clean     убрать payload и мост

## Безопасность
- profiles/blacklist.conf: пакеты, которые не трогаем (GMS и т.п.)
- APK проверяется собственным парсером манифеста: пакет и versionCode
  должны совпадать с планом, иначе payload не собирается
- Перед заменой: бэкап старой папки + манифест sha256
- В TWRP: проверка хэшей payload, .new + rename, права 755/644,
  selinux-контекст u:object_r:system_file:s0, результат в result.txt
- Проверка свободного места в /system до перезагрузки

## Требования
Root (Magisk), BusyBox, TWRP с поддержкой OpenRecoveryScript,
Termux, батарея >= 30%.
Android до 9 включительно. На Android 10 зависит от устройства.
Android 11+ (super-раздел) не поддерживается.
Проверено: Huawei MYA-L22, Android 7.1.2, MT6735, Magisk 23.0.
На других устройствах: сначала Scan и Status, логи присылать в Issues.
