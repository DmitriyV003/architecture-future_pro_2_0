# C4, уровень 3 — Компоненты

Три контейнера разобраны до компонентов: те, где сосредоточен основной
архитектурный риск.

## 3.1. Портал самообслуживания данными

Ключевой результат первой задачи бизнеса — сотрудник получает отчёт
по любым срезам в пределах своего доступа и конструирует собственные отчёты.

Изображения: [PNG](rendered/c3-data-portal.png) · [SVG](rendered/c3-data-portal.svg) ·
исходник [c3-data-portal.mmd](src/c3-data-portal.mmd)

```mermaid
%% C4 уровень 3 — Компоненты контейнера «Портал самообслуживания данными».
flowchart TB
    analyst["Бизнес-пользователь домена<br/><i>[Person]</i>"]
    dpo["Data Product Owner<br/><i>[Person]</i>"]

    subgraph portal["Контейнер: Портал самообслуживания данными"]
        direction TB
        ui["UI конструктора отчётов<br/><i>[Component: React]</i><br/>срезы, фильтры, визуализации<br/>без написания SQL"]
        catalogui["Витрина дата-продуктов<br/><i>[Component: React]</i><br/>поиск по каталогу, описание,<br/>владелец, SLA, свежесть"]
        bff["BFF портала<br/><i>[Component: Go]</i><br/>сборка ответов, кеширование"]
        qbuilder["Сборщик запросов<br/><i>[Component: Go]</i><br/>UI-модель → SQL по семантике"]
        policy["Точка принятия решений о доступе<br/><i>[Component: Go + OPA]</i><br/>вычисляет права ДО запроса"]
        rls["Инжектор фильтров и маскирования<br/><i>[Component: Go]</i><br/>дописывает RLS-условия в SQL,<br/>маскирует запрещённые поля"]
        exec["Исполнитель запросов<br/><i>[Component: Go]</i><br/>маршрутизация: ClickHouse или Trino,<br/>лимиты и таймауты"]
        sched["Планировщик регулярных отчётов<br/><i>[Component: Go]</i><br/>рассылки, выгрузки"]
        audit["Аудит обращений к данным<br/><i>[Component: Go]</i><br/>кто, что, когда, по какому основанию"]
        quota["Контроль стоимости и квот<br/><i>[Component: Go]</i><br/>лимит на домен и пользователя"]
    end

    iam["Управление доступом<br/><i>[Container: Keycloak]</i>"]
    semantic["Семантический слой<br/><i>[Container: dbt + метрик-слой]</i>"]
    catalog["Каталог данных<br/><i>[Container: DataHub]</i>"]
    marts[("Быстрые витрины<br/><i>[Container: ClickHouse]</i>")]
    query["Движок запросов<br/><i>[Container: Trino]</i>"]
    log[("Журнал аудита<br/><i>[Container: неизменяемое хранилище]</i>")]

    analyst -->|"собирает отчёт"| ui
    analyst --> catalogui
    dpo -->|"публикует дата-продукт<br/>и его контракт"| catalogui

    ui --> bff
    catalogui --> bff
    bff --> qbuilder
    bff --> catalog
    bff -->|"проверка токена и ролей"| iam

    qbuilder -->|"определения метрик<br/>и измерений"| semantic
    qbuilder --> policy
    policy -->|"разрешено / запрещено / <br/>разрешено с ограничением"| rls
    rls --> exec

    exec -->|"интерактивные срезы"| marts
    exec -->|"тяжёлые и федеративные запросы"| query
    exec --> quota
    exec --> audit
    sched --> exec
    audit --> log

    note["Медицинские карты, истории болезни<br/>и результаты исследований в портал<br/>не попадают: их нет ни в витринах,<br/>ни в семантическом слое.<br/>Ограничение реализовано контрактами<br/>дата-продуктов, а не только правами"]

    note -.- policy

    classDef person fill:#08427b,stroke:#052e56,color:#fff
    classDef component fill:#85bbf0,stroke:#5d82a8,color:#000
    classDef container fill:#438dd5,stroke:#2e6295,color:#fff
    classDef noteStyle fill:#fff2cc,stroke:#d6b656,color:#333
    classDef group fill:#ffffff,stroke:#cccccc,color:#333

    class analyst,dpo person
    class ui,catalogui,bff,qbuilder,policy,rls,exec,sched,audit,quota component
    class iam,semantic,catalog,marts,query,log container
    class note noteStyle
    class portal group
```

### На что смотреть

**Права вычисляются до запроса, а не фильтруют результат.** Точка принятия
решений о доступе отвечает на вопрос «что этому пользователю вообще можно»,
после чего инжектор дописывает условия уровня строк и маскирует запрещённые
поля прямо в SQL. Пользователь не может получить лишнее даже теоретически —
запрос за эти данные не будет построен.

**Ограничение на медицинские данные реализовано контрактом, а не правами.**
Медкарт, историй болезни и результатов исследований нет ни в витринах,
ни в семантическом слое, поэтому конструктор физически не может их предложить.
Права — второй рубеж, а не первый.

**Контроль стоимости — часть портала, а не внешний отчёт.** Квоты, таймауты
и лимиты применяются в момент исполнения. Это ответ на риск A7: масштабируемый
портал самообслуживания без ограничителей превращается в генератор запросов,
которые кладут платформу.

**Аудит пишется в неизменяемое хранилище** — требование и 152-ФЗ, и ЦБ.

## 3.2. Домен «Платежи и расчёты» — пилот первого этапа

Один из двух доменов пилота (0–6 мес). На нём отрабатываются единые принципы
работы с событиями, очередями DLQ и каталогом схем, которые затем переносятся
на остальные домены.

Изображения: [PNG](rendered/c3-payments-domain.png) ·
[SVG](rendered/c3-payments-domain.svg) ·
исходник [c3-payments-domain.mmd](src/c3-payments-domain.mmd)

```mermaid
%% C4 уровень 3 — Компоненты домена «Платежи и расчёты» (пилот первого этапа, 0–6 мес).
flowchart TB
    gw["API Gateway<br/><i>[Container]</i>"]

    subgraph payments["Контейнер: Домен «Платежи и расчёты» [Go]"]
        direction TB
        api["HTTP API платежей<br/><i>[Component: Go, chi]</i><br/>идемпотентные операции<br/>по ключу запроса"]
        cmd["Обработчик команд<br/><i>[Component: Go]</i><br/>валидация, применение правил"]
        agg["Агрегат «Платёж»<br/><i>[Component: Go]</i><br/>инварианты: сумма, статус,<br/>переход состояний"]
        ledger["Регистр проводок<br/><i>[Component: Go]</i><br/>двойная запись, только append"]
        saga["Оркестратор саги расчёта<br/><i>[Component: Go]</i><br/>компенсации вместо<br/>распределённых транзакций"]
        outbox["Публикатор transactional outbox<br/><i>[Component: Go]</i><br/>событие и запись в БД<br/>в одной транзакции"]
        consumer["Обработчик входящих событий<br/><i>[Component: Go]</i><br/>идемпотентность по ключу события"]
        retry["Политика повторов и DLQ<br/><i>[Component: Go]</i><br/>экспоненциальная задержка,<br/>после N попыток — в DLQ"]
        proj["Проекция для чтения<br/><i>[Component: Go]</i><br/>витрина остатков и статусов"]
        antifraud["Правила лимитов и антифрода<br/><i>[Component: Go]</i>"]
    end

    db[("БД домена<br/><i>[Container: PostgreSQL]</i><br/>таблицы состояния + outbox")]
    kafka["Брокер событий<br/><i>[Container: Kafka]</i>"]
    schema["Реестр схем<br/><i>[Container: Schema Registry]</i>"]
    dlq["DLQ<br/><i>[Container: Kafka topic]</i>"]
    nspk["НСПК / эквайринг<br/><i>[External System]</i>"]
    acl["Антикоррупционный слой<br/><i>[Container: мост к легаси]</i>"]

    gw --> api
    api --> cmd
    cmd --> antifraud
    cmd --> agg
    agg --> ledger
    agg --> db
    ledger --> db
    cmd --> saga
    saga -->|"вызовы с компенсацией"| nspk

    agg -->|"запись события<br/>в той же транзакции"| outbox
    outbox --> db
    outbox -->|"ПлатёжПроведён,<br/>ПлатёжОтклонён"| kafka
    outbox -.->|"проверка совместимости схемы<br/>перед публикацией"| schema

    kafka -->|"КлиентЗарегистрирован,<br/>КредитныйДоговорСоздан"| consumer
    consumer --> retry
    retry -->|"после исчерпания попыток"| dlq
    consumer --> proj
    proj --> db

    acl -.->|"события из легаси<br/>на период миграции"| kafka

    note["Пилот первого этапа: домен первым<br/>получает outbox, DLQ и контракты схем.<br/>Отсюда практики переносятся<br/>в остальные домены"]
    note -.- outbox

    classDef component fill:#85bbf0,stroke:#5d82a8,color:#000
    classDef container fill:#438dd5,stroke:#2e6295,color:#fff
    classDef external fill:#999999,stroke:#6b6b6b,color:#fff
    classDef legacybox fill:#b85450,stroke:#8a3d3a,color:#fff
    classDef noteStyle fill:#fff2cc,stroke:#d6b656,color:#333
    classDef group fill:#ffffff,stroke:#cccccc,color:#333

    class api,cmd,agg,ledger,saga,outbox,consumer,retry,proj,antifraud component
    class gw,db,kafka,schema,dlq container
    class nspk external
    class acl legacybox
    class note noteStyle
    class payments group
```

### На что смотреть

**Transactional outbox** — изменение состояния и запись события происходят
в одной транзакции базы данных, публикация идёт отдельным процессом.
Событие не может потеряться и не может быть опубликовано без изменения
состояния. Это ответ на риск T9.

**Идемпотентность с обеих сторон.** API принимает ключ запроса, обработчик
входящих событий — ключ события. Повторная доставка не приводит к двойному
списанию.

**Сага с компенсациями вместо распределённой транзакции.** Расчёт, затрагивающий
внешнюю платёжную систему, не держит блокировку через сеть, а откатывается
компенсирующими операциями.

**DLQ с политикой повторов и разбором.** Сообщение, не обработанное за N попыток,
уходит в DLQ — и это инцидент с ответственным, а не молчаливая потеря.

**Регистр проводок только на добавление.** Двойная запись и неизменяемость —
требование к финансовому учёту, которое не меняется от смены архитектуры.

## 3.3. Мост совместимости с DWH и Camel

Контейнер, существование которого ограничено по времени. Показан отдельно,
потому что от его устройства зависит, удастся ли вообще отключить легаси.

Изображения: [PNG](rendered/c3-legacy-bridge.png) ·
[SVG](rendered/c3-legacy-bridge.svg) ·
исходник [c3-legacy-bridge.mmd](src/c3-legacy-bridge.mmd)

```mermaid
%% C4 уровень 3 — Компоненты моста совместимости с DWH и Camel (этапы 2–3, выводится к 36 месяцу).
flowchart TB
    subgraph bridge["Контейнер: Антикоррупционный слой [Go]"]
        direction TB
        cdcin["Приёмник CDC<br/><i>[Component: Go]</i><br/>читает поток изменений DWH"]
        camelin["Адаптер маршрутов Camel<br/><i>[Component: Go]</i><br/>принимает сообщения<br/>существующих маршрутов"]
        translate["Транслятор моделей<br/><i>[Component: Go]</i><br/>таблицы и XML легаси →<br/>доменные события"]
        dedup["Дедупликация и упорядочивание<br/><i>[Component: Go]</i><br/>ключ идемпотентности,<br/>восстановление порядка"]
        contract["Валидатор контрактов<br/><i>[Component: Go]</i><br/>событие обязано<br/>соответствовать схеме"]
        pubout["Публикатор в магистраль<br/><i>[Component: Go]</i>"]
        backfeed["Обратный шлюз в легаси<br/><i>[Component: Go]</i><br/>события → таблицы DWH<br/>пока жива старая отчётность"]
        quarantine["Карантин несоответствий<br/><i>[Component: Go]</i><br/>всё, что не легло в контракт"]
        metrics["Метрики вывода легаси<br/><i>[Component: Go]</i><br/>сколько интеграций осталось,<br/>объём трафика через мост"]
    end

    dwh[("DWH SQL Server 2008<br/><i>[Container: legacy]</i>")]
    camel["ESB Apache Camel<br/><i>[Container: legacy]</i>"]
    connect["Kafka Connect + Debezium<br/><i>[Container]</i>"]
    kafka["Брокер событий<br/><i>[Container: Kafka]</i>"]
    schema["Реестр схем<br/><i>[Container: Schema Registry]</i>"]
    dlq["DLQ и карантинный топик<br/><i>[Container: Kafka]</i>"]
    obs["Наблюдаемость<br/><i>[Container: Prometheus / Grafana]</i>"]

    dwh --> connect
    connect --> cdcin
    camel --> camelin

    cdcin --> translate
    camelin --> translate
    translate --> dedup
    dedup --> contract
    contract -->|"соответствует"| pubout
    contract -->|"не соответствует"| quarantine
    quarantine --> dlq
    pubout --> kafka
    pubout -.->|"регистрация и проверка схемы"| schema

    kafka --> backfeed
    backfeed -->|"только на период<br/>сосуществования"| dwh

    metrics --> obs

    note["Мост существует ради вывода легаси,<br/>а не ради его сохранения.<br/>Метрика «доля трафика через мост»<br/>убывает по плану и на 36 месяце<br/>обязана достичь нуля вместе<br/>с отключением DWH и Camel"]
    note -.- metrics

    classDef component fill:#85bbf0,stroke:#5d82a8,color:#000
    classDef container fill:#438dd5,stroke:#2e6295,color:#fff
    classDef legacybox fill:#b85450,stroke:#8a3d3a,color:#fff
    classDef noteStyle fill:#fff2cc,stroke:#d6b656,color:#333
    classDef group fill:#ffffff,stroke:#cccccc,color:#333

    class cdcin,camelin,translate,dedup,contract,pubout,backfeed,quarantine,metrics component
    class connect,kafka,schema,dlq,obs container
    class dwh,camel legacybox
    class note noteStyle
    class bridge group
```

### На что смотреть

**Транслятор моделей — суть антикоррупционного слоя.** Таблицы SQL Server
и XML-сообщения Camel превращаются в доменные события. Структуры легаси
не протекают в новые домены: иначе через год домены окажутся связаны
той же моделью данных, только через Kafka.

**Валидатор контрактов и карантин.** Всё, что не укладывается в схему,
уходит в карантинный топик, а не публикуется «как есть». Это единственный
способ не занести в новую архитектуру мусор, накопленный за годы.

**Обратный шлюз в DWH** нужен, пока жива старая отчётность: события
возвращаются в хранилище, чтобы существующие отчёты продолжали работать
в период сосуществования. Он отключается первым.

**Метрика вывода легаси встроена в мост.** Компонент считает, сколько
интеграций осталось и какой объём трафика идёт через мост. Это прямой ответ
на риск A6: временное решение остаётся временным только тогда, когда
его убывание измеряется и видно руководству.
