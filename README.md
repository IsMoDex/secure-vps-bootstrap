# Ansible VPN Bootstrap (только Docker)

Этот репозиторий подготавливает Debian/Ubuntu сервер строго в следующем порядке:

1. `sudoers`
2. `ufw`
3. `fail2ban`
4. `rsync`
5. `bbr/sysctl`
6. `таймсинхронизация` (`chrony` или `systemd-timesyncd`)
7. Новый sudo-пользователь (`modex`) только с SSH-ключом
8. `3x-ui` (установка панели и systemd-сервиса из официального GitHub release)
9. `ssh_hardening` (запрет входа `root` и запрет парольной аутентификации SSH)

## Структура репозитория

- `playbooks/bootstrap.yml` - основной playbook
- `inventories/vpn/hosts.ini.example` - шаблон inventory (реальный `hosts.ini` игнорируется git)
- `inventories/vpn/group_vars/all.yml` - все настраиваемые параметры
- `inventories/vpn/group_vars/private.local.yml.example` - шаблон локальных чувствительных переменных
- `roles/*` - реализация ролей
- `Dockerfile`, `docker-compose.yml`, `docker-compose.win.yml` - запуск через Docker

## Конфигурация по умолчанию

Значения по умолчанию определены в `inventories/vpn/group_vars/all.yml`.

Основные параметры:

- Устойчивость bootstrap для свежего Ubuntu:
  ожидание SSH (`bootstrap_wait_for_ssh_timeout`), ожидание `cloud-init`, единый прогрев apt-cache с retry/lock-timeout
  (учтён случай, когда `cloud-init status --wait` возвращает `rc=2` при `status: done`)
- Firewall включен, по умолчанию: `deny incoming`, `allow outgoing`
- Публичные порты firewall:
  `22/tcp` (SSH), `80/tcp` (HTTP для ACME/TLS), `443/tcp` (HTTPS/xray), `2096/tcp` (inbound xray), `6363/tcp` (панель x-ui)
- Локальные порты firewall (только loopback):
  `11111/tcp`, `62789/tcp` с `127.0.0.1` и `::1`
- Fail2ban включен для SSH
- Fail2ban backend по умолчанию: `systemd`, `banaction: ufw` (с fallback и проверкой `fail2ban-client -t`)
- На время bootstrap fail2ban запускается в конце playbook (`fail2ban_defer_start_until_end: true`)
- Текущий IP управляющей машины автоматически добавляется в `ignoreip` (`fail2ban_add_current_ssh_client_to_ignoreip: true`)
- Временный bootstrap IP автоматически удаляется из `ignoreip` в самом конце (`fail2ban_cleanup_runtime_ignoreip_at_end: true`)
- BBR включен с базовыми TCP sysctl-настройками
- Провайдер синхронизации времени: `chrony`
- Часовой пояс: `Europe/Moscow`
- Админ-пользователь: `modex`
- Пароль админ-пользователя (для `sudo`): `modex`
- SSH-ключ админ-пользователя храните в локальном файле
  `inventories/vpn/group_vars/private.local.yml` (он игнорируется git)
- `3x-ui` включен (`xui_enable: true`), порт панели: `6363`, логин/пароль панели: `modex/modex`
- Для группы `sudo` пароль по умолчанию обязателен (`sudoers_no_password: false`)
- SSH hardening:
  `PermitRootLogin no`, `PasswordAuthentication no`, `KbdInteractiveAuthentication no`, `ChallengeResponseAuthentication no`

## 1) Подготовьте inventory

Скопируйте шаблон и заполните локальный inventory:

```bash
cp inventories/vpn/hosts.ini.example inventories/vpn/hosts.ini
```

Отредактируйте `inventories/vpn/hosts.ini`:

```ini
[vpn]
vpn1 ansible_host=<SERVER_IP> ansible_user=root ansible_port=22
```

Скопируйте шаблон локальных приватных переменных:

```bash
cp inventories/vpn/group_vars/private.local.yml.example inventories/vpn/group_vars/private.local.yml
```

Заполните в `inventories/vpn/group_vars/private.local.yml` реальный `admin_user_ssh_pubkey`.

## 2) Соберите docker-образ

Linux/macOS и Windows:

```bash
docker compose build
```

## 3) Запустите playbook из Docker

### Linux/macOS

```bash
docker compose run --rm ansible -i inventories/vpn/hosts.ini playbooks/bootstrap.yml
```

### Windows PowerShell

```powershell
docker compose -f docker-compose.win.yml run --rm ansible -i inventories/vpn/hosts.ini playbooks/bootstrap.yml
```

## Дополнительные запуски

### Режим проверки (`--check`)

Linux/macOS:

```bash
docker compose run --rm ansible -i inventories/vpn/hosts.ini playbooks/bootstrap.yml --check
```

Windows PowerShell:

```powershell
docker compose -f docker-compose.win.yml run --rm ansible -i inventories/vpn/hosts.ini playbooks/bootstrap.yml --check
```

### Запуск на одном хосте

Linux/macOS:

```bash
docker compose run --rm ansible -i inventories/vpn/hosts.ini playbooks/bootstrap.yml --limit vpn1
```

Windows PowerShell:

```powershell
docker compose -f docker-compose.win.yml run --rm ansible -i inventories/vpn/hosts.ini playbooks/bootstrap.yml --limit vpn1
```

## Примечания

- Проект сейчас поддерживает только Debian/Ubuntu хосты.
- Первый bootstrap-запуск должен быть под `root`. При `require_root_for_bootstrap: true` это требование действует до создания пользователя `modex`.
- Не прерывайте первый запуск, пока все задачи не завершатся и не будет создан пользователь `modex`.
- В конце playbook применяется SSH hardening: вход под `root` и вход по паролю отключаются.
- После этого подключайтесь по ключу пользователем `modex`.
- Hardening применяется через ранний drop-in `/etc/ssh/sshd_config.d/00-hardening.conf` и закрепляется в `/etc/ssh/sshd_config`.
- Если есть `/etc/ssh/sshd_config.d/50-cloud-init.conf`, playbook принудительно переводит `PasswordAuthentication` в `no`.
- Если в inventory указан `ansible_user=root`, Docker entrypoint автоматически добавляет `--ask-pass` и запрашивает SSH-пароль.
- В парольном режиме entrypoint автоматически отключает `publickey`-аутентификацию для SSH, чтобы не копить ложные fail2ban-ошибки во время первого прогона.
- Для управления поведением используйте переменную `ANSIBLE_ASK_PASS`:
  `auto` (по умолчанию), `true`, `false`.
- Fail2ban не требует отдельных inbound-портов; он защищает SSH поверх существующего сетевого доступа.
- Playbook дополнительно проверяет, что fail2ban остается `active` после старта/cleanup; иначе выводит `journalctl` и `/var/log/fail2ban.log`.
- Docker entrypoint копирует смонтированные ключи в `/root/.ssh/` внутри контейнера.
- Для интерактивной работы `ufw` доступен как `/usr/bin/ufw` (создается symlink на системный бинарник).
- Роль `xui` устанавливает `3x-ui` из `https://github.com/MHSanaei/3x-ui/releases`, включает и запускает сервис `x-ui`.
- Для защиты от случайных утечек включите pre-commit hook:
  `git config core.hooksPath .githooks`

## Если запуск оборвался (UNREACHABLE)

Это нормально для частично инициализированного свежего Ubuntu (cloud-init/apt/network). Playbook идемпотентный, поэтому:

1. Просто запустите его снова той же командой.
2. Он продолжит с фактического состояния сервера и доведет конфигурацию до нужного результата.

Возможные последствия частичного прогона:

- часть пакетов уже установлена;
- часть конфигов уже записана;
- пользователь `modex` может быть уже создан или еще нет;
- SSH hardening мог не дойти до применения (если обрыв ранний).
