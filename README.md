# Финансовые схемы БД для тестирования автодокументации

Пять независимых схем финансовых баз данных в формате PostgreSQL. Подходят для проверки генерации документации по структуре БД (таблицы, колонки, связи, комментарии, индексы). Схемы усложнены: добавлены таблицы, представления (VIEW), индексы и **намеренно допущены 2 ошибки** для проверки валидации/автодокументации.

## Схемы (усложнённые)

| Файл | Домен | Таблицы | Особенности |
|------|--------|---------|-------------|
| `schema_01_banking.sql` | Банки | banks, customers, account_types, accounts, transactions, bank_branches, account_blocks, **cards**, **card_transactions**, **overdraft_limits**, **rate_schedules**, **kyc_documents**, **customer_contacts**, **branch_services** + VIEW v_accounts_with_blocks | Карты, овердрафт, тарифы, KYC, контакты, услуги филиалов |
| `schema_02_investments.sql` | Инвестиции | brokers, asset_classes, clients, brokerage_accounts, instruments, positions, trades, dividends, corporate_actions, **orders**, **order_executions**, **margin_loans**, **tax_lots**, **client_documents**, **broker_fees**, **watchlists**, **watchlist_items**, **corporate_action_entitlements** + VIEW v_positions_detail | Заявки, исполнения, маржа, налоговые лоты, документы, комиссии, списки наблюдения, права на корп. действия |
| `schema_03_insurance.sql` | Страхование | insurers, policy_holders, product_types, policies, premiums, claims, claim_payments, insured_objects, **reinsurance_contracts**, **commission_schedules** | Полисы, премии, убытки, перестрахование |
| `schema_04_payments.sql` | Платежи / E-commerce | payment_providers, merchants, customers, payment_methods, orders, payments, refunds, settlements, **disputes**, **webhook_events** | UUID PK, JSONB, споры, вебхуки |
| `schema_05_ledger.sql` | Бухучёт | organizations, chart_of_accounts, cost_centers, contracts, journal_entries, journal_lines, fiscal_periods, account_balances, **entry_approvals** + VIEW **v_account_turnovers** | План счетов, проводки, согласования |

## Две намеренные ошибки (для проверки валидации)

В схемах допущены **2 ошибки** — их может выявить валидатор DDL или автодокументация:

1. **Ошибка 1 (schema_03_insurance.sql)** — неверная ссылка по внешнему ключу: в таблице `premiums` указано `REFERENCES policy(policy_id)`, тогда как таблица называется `policies` (опечатка в имени таблицы).
2. **Ошибка 2 (schema_05_ledger.sql)** — логическая ошибка в CHECK: в таблице `journal_lines` ограничение задано как `CHECK (debit = 0 AND credit = 0)`, тогда как по смыслу в каждой строке проводки должно быть либо дебет, либо кредит, т.е. корректно `debit = 0 OR credit = 0`. Текущий вариант делает невозможным ввод любых ненулевых проводок.

## Что можно проверять в автодокументации

- **Таблицы и колонки** — имена, типы, NULL/NOT NULL, DEFAULT
- **Связи** — PRIMARY KEY, FOREIGN KEY, UNIQUE
- **Ограничения** — CHECK, уникальность
- **Комментарии** — `COMMENT ON TABLE` / `COMMENT ON COLUMN` (есть в схемах 1 и 5)
- **Индексы** — обычные, составные, частичные (WHERE)
- **Представления (VIEW)** — зависимости от таблиц
- **Специфичные типы** — SERIAL, BIGSERIAL, DECIMAL, TIMESTAMP, JSONB, CHAR(3) для валют
- **Валидация** — обнаружение битых FK (несуществующая таблица/колонка) и противоречивых CHECK

## Запуск

Требуется PostgreSQL. Каждую схему можно применить отдельно:

```bash
psql -U user -d test_db -f schema_01_banking.sql
psql -U user -d test_db -f schema_02_investments.sql
# и т.д.
```

Для изоляции тестов лучше использовать отдельные БД или схемы (например, `CREATE SCHEMA banking;` и затем указывать схему в путях к таблицам).
