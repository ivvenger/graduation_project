# Система управления учебными вычислительными средами

## Этап 1. Стенд на Mac M1

Цель первой проверки — запустить одноузловой k3s, подключиться к PostgreSQL с Mac и подтвердить, что на том же компьютере запускается отдельная Linux-ВМ. Заявки и автоматическую выдачу сред добавим следующим этапом.

### 1. Проверка Mac

В терминале macOS из каталога проекта выполни:

```bash
bash scripts/check-mac.sh
```

Скрипт показывает версию системы, CPU, объём памяти, место на диске и наличие утилит. Для стенда потребуются Lima, kubectl и Helm. Если Homebrew установлен, добавь утилиты командой:

```bash
brew install lima kubectl helm
```

При отсутствии Homebrew используй [инструкцию установки](https://brew.sh/). Первый запуск ВМ и PostgreSQL требует доступа в интернет для загрузки образов.

### 2. Linux и Kubernetes

Создай выделенную ВМ для проекта. Начальная конфигурация — 2 виртуальных CPU, 4 GiB памяти и виртуальный диск на 20 GiB. Команды установки выполняй в одной вкладке терминала.

```bash
limactl start --name=diploma-k3s --vm-type=vz --cpus=2 --memory=4 --disk=20 template:k3s
export KUBECONFIG="$(limactl list diploma-k3s --format '{{.Dir}}/copied-from-guest/kubeconfig.yaml')"
kubectl wait --for=condition=Ready nodes --all --timeout=3m
kubectl get nodes -o wide
```

Если в Lima 2.2.1 повторяется `vsock forwarder accept error`, а `limactl shell` возвращает `Connection refused`, переключи SSH существующей ВМ на сетевое соединение:

```bash
limactl stop diploma-k3s &&
limactl edit --set '.ssh.overVsock = false' diploma-k3s &&
limactl start diploma-k3s
```

Проверь узел из гостевой системы командой `limactl shell diploma-k3s sudo k3s kubectl get nodes`. После появления статуса `Ready` задай `KUBECONFIG` в терминале macOS, как показано выше, и повтори `kubectl get nodes` с Mac.

Для следующих запусков используй `limactl start diploma-k3s`. В новой вкладке повтори команду `export KUBECONFIG=...` выше перед работой с kubectl или Helm.

### 3. PostgreSQL

Установи оператор CloudNativePG из официального Helm-репозитория и создай один экземпляр PostgreSQL. Отдельное пространство имён для оператора позволяет сохранить его при удалении учебной базы.

```bash
helm upgrade --install cnpg cloudnative-pg --repo https://cloudnative-pg.github.io/charts --namespace cnpg-system --create-namespace --wait --timeout 5m
kubectl create namespace diploma-lab --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f cluster.yaml
kubectl wait --for=condition=Ready cluster.postgresql.cnpg.io/lab-db -n diploma-lab --timeout=10m
kubectl get pods,pvc -n diploma-lab
helm list -n cnpg-system
```

Для исходной проверки используется версия чарта, доступная на момент установки. Сохрани вывод последней команды и версию PostgreSQL из запроса ниже для последующих замеров.

### 4. Подключение с Mac

На Mac в первой вкладке открой локальный порт до сервиса PostgreSQL:

```bash
kubectl -n diploma-lab port-forward service/lab-db-rw 15432:5432
```

Во второй вкладке выполни следующие команды. Нужен клиент psql. Если он отсутствует, установи `brew install libpq` и выполни `export PATH="$(brew --prefix libpq)/bin:$PATH"`.

```bash
export KUBECONFIG="$(limactl list diploma-k3s --format '{{.Dir}}/copied-from-guest/kubeconfig.yaml')"
PGPASSWORD="$(kubectl -n diploma-lab get secret lab-db-app -o jsonpath='{.data.password}' | base64 -D)" psql -X -v ON_ERROR_STOP=1 -h 127.0.0.1 -p 15432 -U app -d app -c 'SELECT 1 AS connection_ok, version();'
```

Успешная проверка возвращает строку с единицей и версией сервера. Останови перенаправление порта сочетанием Ctrl+C. Команда `limactl stop diploma-k3s` остановит ВМ и сохранит её диск.

### 5. Отдельная аппаратно-виртуализированная ВМ

После остановки ВМ с k3s запусти второй экземпляр Linux напрямую на Mac через Apple Virtualization.framework. Так обе ВМ можно проверить последовательно даже при ограниченной памяти.

```bash
limactl start --name=diploma-linux --vm-type=vz --cpus=2 --memory=2 --disk=12 template:default
limactl shell diploma-linux uname -sm
limactl stop diploma-linux
```

Ожидаемый вывод — `Linux aarch64`. При повторном запуске используй `limactl start diploma-linux`. Это отдельная ВМ, управляемая с macOS. KubeVirt с аппаратным KVM внутри Linux-гостя на M1 в этой конфигурации не используется. Для будущего локального драйвера ВМ предлагаем такой же запуск со стороны macOS.

### Первичные источники

- [Вложенная виртуализация на Mac — Apple](https://developer.apple.com/documentation/virtualization/vzgenericplatformconfiguration/isnestedvirtualizationsupported)
- [Виртуализация через VZ — Lima](https://lima-vm.io/docs/config/vmtype/vz/)
- [Шаблон k3s — Lima](https://lima-vm.io/docs/examples/containers/kubernetes/)
- [Helm-чарт CloudNativePG](https://github.com/cloudnative-pg/charts)
