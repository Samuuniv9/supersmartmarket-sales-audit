# SuperSmartMarket sales audit

Why a retailer's past revenue kept changing, and how to make it stop.

OpenClassrooms Data Engineer program, project 4. The company is a training scenario. SQL comments are in French.

## The problem

The dashboard showed €275,186.59 for 14 August 2024 on the day, then €284,243.88 two days later. Nobody could explain the change.

## What I found

| Finding | Evidence |
|---|---|
| Sales were added to a past day | 1,379 items entered on 15 August, when stores were closed, but dated 14 August: €9,057.29, the exact gap |
| Past revenue followed current prices | 575 price changes, and no price stored with the sale |
| Writes could not be traced | 207,469 of 207,489 log lines came from an account missing from the employee table |
| Few quality checks | 136 dates written in the price field, 1,806 barcodes missing their leading zeros |

These figures come from the training dataset, which is not published here.

## What I propose, tested in a prototype

- Close each day: a trigger refuses any sale added to a closed day
- Allow corrections only through a procedure that requires a reason
- Store the price with each sale
- Log every write automatically, with the values before and after
- Give each role only the rights it needs

Seven tests replay the incidents on the corrected database.

## Data model

![Relational schema: sales linked to calendar, product, customer and employee, with a separate log table](docs/schema_relationnel.jpg)

## Run it

You need PostgreSQL 16 or later. Start from an empty database:

```bash
createdb supersmartmarket
psql -d supersmartmarket -f sql/tout_executer.sql
```

Every test line should start with `OK`. The tests are rolled back at the end, so the database stays clean.

| Script | Purpose |
|---|---|
| `01_creation_tables.sql` | Star schema and log table |
| `02_donnees_exemple.sql` | Invented sample data that replays the incident on a small scale |
| `03_controles.sql` | Row counts, orphan keys, dates and encoding |
| `04_requetes_chiffre_affaires.sql` | Revenue by day, customer and employee |
| `05_requetes_logs.sql` | Log analysis, including the cause of the gap |
| `06_mesures_correctives.sql` | Triggers, audit log, procedure, views and roles |
| `07_tests_mesures.sql` | Seven tests of the corrective measures |

With the sample data, 14 late items add 83.93 to a day that first showed 4,174.00. The expected values written in the script comments refer to the training dataset.

## Limitations

- The company uses SQL Server and a separate analysis cube. The rules would need adapting.
- Only one day of sales was available.

## Data protection

The training dataset contains employee names, emails and password hashes. It is excluded from this repository. All names, identifiers and passwords in the sample data are invented.

## Author

Samuel Nubery, Data Engineer in Training. I work with AI assistants for code and documentation. Results are checked against the source data.
