# C4, уровень 2 — Контейнеры

Целевое состояние на 36 месяц. Разделено на два вида, чтобы каждый оставался
читаемым: операционный ландшафт и аналитическая платформа.

## 2а. Операционный ландшафт

Изображения: [PNG](rendered/c2-containers-operational.png) ·
[SVG](rendered/c2-containers-operational.svg) ·
исходник [c2-containers-operational.mmd](src/c2-containers-operational.mmd)

```mermaid
%% C4 уровень 2а — Контейнеры операционного ландшафта. Целевое состояние, 36 месяц.
flowchart TB
    subgraph channels["Каналы"]
        direction LR
        opui["Веб-АРМ оператора клиники<br/><i>[Container: React / TypeScript]</i><br/>замена PowerBuilder"]
        mobile["Мобильное приложение пациента<br/><i>[Container: Kotlin / Swift]</i>"]
        ibank["Интернет-банк<br/><i>[Container: React / Kotlin]</i>"]
    end

    gw["API Gateway и BFF<br/><i>[Container: Envoy + Go]</i><br/>аутентификация, квоты, маршрутизация"]

    subgraph domains["Домены-продукты — у каждого своя БД и свой релизный цикл"]
        direction LR
        patient["Пациентский поток<br/><i>[Container: Go + PostgreSQL]</i><br/>запись, визиты, маршрутизация"]
        client["Клиенты и MDM<br/><i>[Container: Go + PostgreSQL]</i><br/>единый профиль, согласия"]
        payments["Платежи и расчёты<br/><i>[Container: Go + PostgreSQL]</i><br/>эквайринг, СБП, выписки"]
        lending["Кредитование<br/><i>[Container: Java + PostgreSQL]</i><br/>заявки, договоры, график"]
        staff["Персонал и расписание<br/><i>[Container: Go + PostgreSQL]</i>"]
        supply["Склад и закупки<br/><i>[Container: Go + PostgreSQL]</i>"]
        partnergw["Шлюз партнёров<br/><i>[Container: Go + PostgreSQL]</i><br/>фарма, вендор оборудования"]
    end

    subgraph clinical["🔒 Изолированный медицинский контур"]
        direction LR
        ehr["Сервис медицинских карт<br/><i>[Container: Java / Spring]</i>"]
        ehrdb[("Хранилище ЭМК<br/><i>[Container: PostgreSQL, шифрование]</i>")]
        pacs[("Архив исследований PACS<br/><i>[Container: Object Storage, DICOM]</i>")]
        ai["ИИ-сервисы диагностики<br/><i>[Container: Python / FastAPI]</i>"]
        mlreg["Реестр моделей и фичей<br/><i>[Container: MLflow + Feast]</i>"]
    end

    subgraph backbone["Событийная магистраль"]
        direction LR
        kafka["Брокер событий<br/><i>[Container: Apache Kafka]</i><br/>единственный способ<br/>междоменного обмена"]
        schema["Реестр схем и контрактов<br/><i>[Container: Schema Registry]</i>"]
        dlq["DLQ и топики повторов<br/><i>[Container: Kafka]</i>"]
    end

    subgraph legacy["Мост совместимости — выводится к 36 месяцу"]
        direction LR
        acl["Антикоррупционный слой<br/><i>[Container: Go]</i>"]
        camel["ESB Apache Camel<br/><i>[Container: legacy]</i>"]
        dwh[("DWH SQL Server 2008<br/><i>[Container: legacy, read-only]</i>")]
        connect["CDC<br/><i>[Container: Debezium]</i>"]
    end

    analytics["Аналитическая платформа<br/><i>[см. диаграмму C2б]</i>"]
    ext["Внешние системы<br/><i>[НСПК, БКИ, ЕГИСЗ, партнёры]</i>"]

    opui --> gw
    mobile --> gw
    ibank --> gw

    gw --> domains
    gw --> ehr

    ehr --> ehrdb
    ehr --> pacs
    ehr -->|"снимок готов к анализу"| ai
    ai --> pacs
    ai --> mlreg

    domains <-->|"публикация и подписка<br/>на доменные события"| kafka
    kafka --- schema
    kafka --- dlq

    ehr -.->|"ТОЛЬКО обезличенные факты:<br/>исследование проведено, код услуги,<br/>длительность — без содержания карт"| kafka
    ai -.->|"обезличенный результат:<br/>класс, уверенность, время"| kafka

    dwh --> connect
    connect --> acl
    camel --> acl
    acl -->|"легаси-модели,<br/>переведённые в события"| kafka

    kafka --> analytics
    partnergw <--> ext
    payments <--> ext
    lending <--> ext

    classDef container fill:#438dd5,stroke:#2e6295,color:#fff
    classDef isolated fill:#7d5ba6,stroke:#5a3f79,color:#fff
    classDef legacybox fill:#b85450,stroke:#8a3d3a,color:#fff
    classDef external fill:#999999,stroke:#6b6b6b,color:#fff
    classDef group fill:#ffffff,stroke:#cccccc,color:#333
    classDef groupClinical fill:#f6f0fb,stroke:#7d5ba6,color:#333
    classDef groupLegacy fill:#fff0ee,stroke:#b85450,color:#333

    class opui,mobile,ibank,gw,patient,client,payments,lending,staff,supply,partnergw,kafka,schema,dlq container
    class ehr,ehrdb,pacs,ai,mlreg isolated
    class acl,camel,dwh,connect legacybox
    class analytics,ext external
    class channels,domains,backbone group
    class clinical groupClinical
    class legacy groupLegacy
```

### Ключевые решения этого вида

**Домены общаются только через магистраль событий.** Синхронных вызовов между
доменами на критическом пути нет — это прямое требование целевого состояния
из задания. У каждого домена своя база данных; чтение чужих таблиц технически
невозможно, а не запрещено регламентом.

**Медицинский контур изолирован.** Медицинские карты, истории болезни и архив
исследований живут в отдельном сегменте с собственным шифрованием. В магистраль
из него уходят **только обезличенные факты**: «исследование проведено»,
код услуги, длительность, класс и уверенность результата ИИ. Содержание карт
не покидает контур. Это реализация требования «в витрину данных медицинские
карты не включаются» на уровне архитектуры, а не настроек доступа.

**PowerBuilder заменён веб-АРМ.** Легаси-клиент — единственная система, которую
нельзя оставить даже как мост: он привязан к прямому доступу в DWH и блокирует
перевод хранилища в режим только чтения.

**Легаси сведено к мосту.** DWH переводится в режим только чтения и отдаёт
изменения через CDC; Camel не принимает новых интеграций. Антикоррупционный
слой переводит легаси-модели в доменные события, не пуская структуры
SQL Server 2008 внутрь новых доменов. Обе системы отключаются к 36 месяцу.

## 2б. Аналитическая платформа

Изображения: [PNG](rendered/c2-containers-analytics.png) ·
[SVG](rendered/c2-containers-analytics.svg) ·
исходник [c2-containers-analytics.mmd](src/c2-containers-analytics.mmd)

```mermaid
%% C4 уровень 2б — Контейнеры аналитической платформы (Data Mesh). Целевое состояние, 36 месяц.
flowchart TB
    analyst["Бизнес-пользователь домена<br/><i>[Person]</i>"]
    dpo["Data Product Owner<br/><i>[Person]</i>"]

    kafka["Брокер событий<br/><i>[Container: Apache Kafka]</i><br/><i>см. диаграмму C2а</i>"]

    subgraph ingest["Приём данных"]
        direction LR
        stream["Потоковая обработка<br/><i>[Container: Apache Flink]</i><br/>near-real-time агрегаты,<br/>оконные функции"]
        batch["Пакетная загрузка<br/><i>[Container: Kafka Connect → Iceberg]</i><br/>сырые события в историю"]
    end

    subgraph storage["Хранение — дата-продукты доменов"]
        direction LR
        lake[("Озеро-склад<br/><i>[Container: Object Storage + Apache Iceberg]</i><br/>слой владения: каждая таблица<br/>принадлежит домену")]
        marts[("Быстрые витрины<br/><i>[Container: ClickHouse]</i><br/>интерактивные отчёты,<br/>отклик секунды")]
    end

    subgraph serve["Доступ к данным"]
        direction LR
        query["Движок запросов<br/><i>[Container: Trino]</i><br/>федеративные запросы<br/>между доменами"]
        semantic["Семантический слой<br/><i>[Container: dbt + метрик-слой]</i><br/>единые определения показателей:<br/>выручка, LTV, загрузка клиники"]
    end

    subgraph govern["Управление данными"]
        direction LR
        catalog["Каталог данных и контрактов<br/><i>[Container: DataHub]</i><br/>поиск, владелец, SLA,<br/>происхождение, свежесть"]
        gov["Политики доступа<br/><i>[Container: OPA + политики уровня строк]</i><br/>маскирование, RLS"]
        quality["Контроль качества данных<br/><i>[Container: Great Expectations]</i><br/>проверки на каждой загрузке"]
        audit[("Журнал обращений<br/><i>[Container: неизменяемое хранилище]</i><br/>требование 152-ФЗ и ЦБ")]
    end

    portal["<b>Портал самообслуживания данными</b><br/><i>[Container: React / TypeScript]</i><br/>конструктор отчётов и срезов<br/><i>компоненты — диаграмма C3-1</i>"]

    dwh[("DWH SQL Server 2008<br/><i>[Container: legacy]</i><br/>разовая историческая выгрузка")]

    kafka --> stream
    kafka --> batch
    stream --> marts
    stream --> lake
    batch --> lake
    dwh -.->|"один раз при миграции,<br/>затем связь отключается"| lake

    lake --> query
    marts --> query
    semantic --> query
    semantic --> marts

    quality -.->|"блокирует публикацию<br/>некачественного дата-продукта"| lake
    catalog -.->|"метаданные и контракты"| lake
    gov -.->|"проверка прав<br/>на каждый запрос"| query

    analyst -->|"строит отчёт сам,<br/>без обращения в ИТ"| portal
    dpo -->|"публикует дата-продукт,<br/>отвечает за SLA"| catalog

    portal --> semantic
    portal --> catalog
    portal --> query
    portal --> audit

    note["Медкарт, историй болезни и результатов<br/>исследований здесь нет — ни в озере,<br/>ни в витринах, ни в семантическом слое.<br/>Это ограничение контракта дата-продукта"]
    note -.- lake

    classDef person fill:#08427b,stroke:#052e56,color:#fff
    classDef container fill:#438dd5,stroke:#2e6295,color:#fff
    classDef legacybox fill:#b85450,stroke:#8a3d3a,color:#fff
    classDef noteStyle fill:#fff2cc,stroke:#d6b656,color:#333
    classDef group fill:#ffffff,stroke:#cccccc,color:#333

    class analyst,dpo person
    class kafka,stream,batch,lake,marts,query,semantic,catalog,gov,quality,audit,portal container
    class dwh legacybox
    class note noteStyle
    class ingest,storage,serve,govern group
```

### Ключевые решения этого вида

**Данные приходят из магистрали, а не из систем-источников.** Аналитика
подписывается на те же события, что и домены, поэтому подключение нового
бизнес-направления не требует новой ETL-цепочки — достаточно, чтобы домен
публиковал события по контракту.

**Два слоя хранения под разные задачи.** Историю держит озеро-склад
на Iceberg — это дёшево и позволяет федеративные запросы. Интерактивные
отчёты обслуживает ClickHouse с откликом в секунды. Портал маршрутизирует
запрос сам, пользователь про это не знает.

**Семантический слой — единственный источник определений показателей.**
Он отвечает на риск расхождения метрик между доменами (A8): «выручку»
нельзя посчитать в обход слоя, потому что в конструкторе нет другой выручки.

**Управление данными вынесено в отдельную группу контейнеров.** Каталог,
политики доступа, контроль качества и журнал обращений — не приложение
к платформе, а её часть. Без них Data Mesh превращается в набор
несогласованных выгрузок.

**Переход от пакетной обработки к near-real-time** обеспечивается потоковой
веткой: Flink считает витрины на лету. Пакетная ветка остаётся для истории.
Это отвечает долгосрочной цели «переход от batch к near-real-time».
