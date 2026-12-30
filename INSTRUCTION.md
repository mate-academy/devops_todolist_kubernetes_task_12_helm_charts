# Розгортання todoapp за допомогою Helm

## Що потрібно

Docker, kind, kubectl і Helm.

## Розгортання

1. Створити кластер:

```bash
kind create cluster --config cluster.yml
```

2. Запустити скрипт із кореня репозиторію:

```bash
bash bootstrap.sh
```

Скрипт:
- додає taint `app=mysql:NoSchedule` на ноди з лейблом `app=mysql`;
- встановлює Ingress Controller на control-plane і чекає, доки він запуститься;
- встановлює чарт `todoapp` разом із сабчартом `mysql`.

Чарт лежить у `.infrastructure/helm-chart/todoapp`, усі параметри — у `values.yaml` кожного чарту.

## Перевірка

1. Чарт проходить перевірку, у кінці `0 chart(s) failed`:

```bash
helm lint .infrastructure/helm-chart/todoapp
```

2. Реліз `todoapp` має статус `deployed`:

```bash
helm list
```

3. Поди `mysql-0` і `mysql-1` мають статус `Running` і працюють на нодах з лейблом `app=mysql`:

```bash
kubectl get pods -n mysql -o wide
kubectl get nodes -l app=mysql
```

4. Два поди `todoapp` мають статус `Running`:

```bash
kubectl get pods -n todoapp
```

5. HPA, Ingress, диски та секрети створені:

```bash
kubectl get hpa,ing,pvc,secret -n todoapp
```

6. Застосунок відкривається в браузері: http://localhost

Повний стан кластера збережено у файлі `output.log`.

## Видалення

```bash
kind delete cluster
```