# PrestaShop – Test Automation with Robot Framework + SQL

[![Robot Framework Tests](../../actions/workflows/robot-tests.yml/badge.svg)](../../actions/workflows/robot-tests.yml)

Automated tests of **PrestaShop 8.2**, the open-source e-commerce platform used by about 300,000 online shops,
written with **Robot Framework** (keyword-driven testing). Every action done in the shop or in the back office
is **verified in the database with SQL**: what the customer sees must be what MySQL/MariaDB stores.

> Portfolio project by **Amine Admane** – QA / Test Automation.
> Live test report: [amineadmane.fr/robotframework-prestashop](http://amineadmane.fr/robotframework-prestashop/)

---

## What this project demonstrates

| Skill | Where to look |
|---|---|
| **Keyword-driven testing** | Robot Framework 7: tests read like business sentences (`Add Product To Cart`, `Pay By Bank Wire And Place Order`) |
| **SQL / database testing** | DatabaseLibrary + PyMySQL: about 75 SQL statements (SELECT, INSERT, UPDATE, DELETE) with joins, sub-queries, `GROUP BY`/`HAVING`, parameterised queries (`%s`) |
| **UI automation** | Browser library (Playwright): storefront and back office, strict selectors, waiting for AJAX responses |
| **REST API testing** | RequestsLibrary on the PrestaShop webservice: authentication, permissions, JSON, filters |
| **Cross-layer checks** | UI → database (order placed = order stored), back office → database → storefront, API → database |
| **Test data by SQL** | Vouchers, API keys, stock levels, carrier zones and settings created in the database, then cleaned up |
| **Data-driven tests** | `[Template]` tests: prices of several products, grid counts, orphan checks, wrong logins |
| **Security tests** | Password hashing (bcrypt), identical error for wrong e-mail or password, API key permissions |
| **Data integrity** | 11 pure SQL tests: order totals add up, no orphan records, valid category tree, unique e-mails |
| **Defects found** | 4 real defects of a fresh UK installation, including one that makes ordering impossible and one API security issue |
| **Custom Python library** | [`libraries/ShopLibrary.py`](libraries/ShopLibrary.py): money with `Decimal`, VAT, unique test data |
| **Test environment as code** | [`docker-compose.yml`](docker-compose.yml): PrestaShop + MariaDB installed automatically, a fresh shop for every CI run |
| **Code quality** | Robocop (lint + formatter), `robot --dryrun` before every run |
| **CI/CD** | [GitHub Actions](.github/workflows/robot-tests.yml): on every push and every weekday, report published on GitHub Pages |
| **Documentation** | [`docs/TEST_CASES_EXPLAINED.md`](docs/TEST_CASES_EXPLAINED.md) – every test explained, defects found, problems solved |

## Test coverage

**50 tests** in 7 suites, run against a private shop in Docker.

| Suite | Tests | Content |
|---|---|---|
| 01 Catalog | 8 | Home page vs settings, category count vs SQL, search vs SQL, sorting, prices incl. VAT computed from the tax tables, out-of-stock product set by SQL |
| 02 Customer account | 6 | Registration checked column by column in `ps_customer`, bcrypt password hash, duplicate e-mail, login / logout, wrong credentials, visits recorded |
| 03 Cart and checkout | 6 | Cart totals, empty cart, voucher created by SQL, invalid voucher, **full guest checkout then SQL checks of the order**, shipping cost vs carrier price grid |
| 04 Back office | 6 | Employee login, grid counts vs SQL, order search, order status change → order history, product disabled → 301 redirect |
| 05 Webservice API | 9 | No key / wrong key / missing permission / disabled key, product list and details vs SQL, customer filter, order details, 404 |
| 06 Database integrity | 11 | Installation settings, missing names or stock, negative stock, orphan orders, order totals, status history, unique e-mails, password hashing, category tree |
| 07 Known defects | 4 | Search results for a word that exists nowhere, no carrier for the UK, no payment outside the UK, password hashes exposed by the API |

Tags make it easy to run a part of the suite: `smoke`, `sql`, `api`, `ui`, `security`, `negative`, `e2e`, `known-defect`...

## Project structure

```
tests/                       # Test suites (*.robot), run in file order
├── __init__.robot           # Waits for the shop, opens the database connection, switches e-mails off
├── 01_catalog.robot ... 07_known_defects.robot
resources/                   # Reusable keywords (the "page objects" of Robot Framework)
├── common.resource          # Libraries, variables, browser life cycle
├── database.resource        # SQL keywords (parameterised queries)
├── storefront.resource      # Shop pages: catalog, cart, account, checkout
├── backoffice.resource      # Administration pages and grids
└── webservice.resource      # REST API session and API keys
libraries/ShopLibrary.py     # Python keywords: prices, VAT, unique test data
docker-compose.yml           # PrestaShop 8.2.9 + MariaDB 10.11
robocop.toml                 # Linter configuration
```

## Run it locally

Requirements: Docker, Python 3.10+, Node.js 20+.

```bash
docker compose up -d                 # first start installs the shop: wait 3 to 6 minutes
pip install -r requirements.txt
rfbrowser init chromium              # downloads the Playwright browser
robot --outputdir results tests      # all tests, then open results/report.html
robot --outputdir results --include smoke tests        # smoke tests only
robot --outputdir results --include sql --exclude ui tests   # database and API checks only, no browser
robocop check . && robocop format --check .            # lint and formatting
docker compose down -v               # stop and delete the shop
```

The shop is then available at http://localhost:8080 (back office: http://localhost:8080/admin-dev,
`demo@prestashop.com` / `prestashop_demo`).

## CI pipeline

```
push / pull request / weekday schedule
        │
        ├──► Lint: Robocop check + format check
        │
        ▼
docker compose up (PrestaShop 8.2.9 + MariaDB) ── automatic installation
        │
        ▼
pip install + rfbrowser init → robot --dryrun → wait for the shop → 50 tests
        │
        ▼
Robot Framework report + log (screenshots of failures) → GitHub Pages
```

## Design decisions

- **Why check the database?** The page can show the right total while the stored order is wrong, or the reverse. Reading the tables proves what really happened, and it is how QA engineers investigate bugs in real projects.
- **Why create test data with SQL?** It is fast, it does not depend on the UI being tested, and it can prepare situations that are hard to reach by clicking (a product out of stock, an API key with one permission). Every change is undone at the end of the test.
- **Why parameterised queries?** Values are passed separately from the SQL (`WHERE email = %s`), the same protection against SQL injection that production code must use.
- **Why a private shop in Docker?** Public demo shops are shared, slow and reset at random. A fresh shop for every run gives the same data every time, and the tests can change settings without disturbing anyone.
- **Why keep tests for known defects?** They document the defect where developers look, keep the suite green, and fail as soon as the defect is fixed, which is the signal to replace them with a normal test.
