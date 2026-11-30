# Test Cases Explained

This document describes every automated test of this project: **what** it checks, **how** it works,
and **why** it matters.

**In numbers:** 50 tests in 7 suites, about 75 SQL statements, 4 defects found in a fresh PrestaShop 8.2 installation.

---

## 1. How the tests are built

**Robot Framework, keyword-driven.** A test is a list of keywords written as sentences:
`Add Product To Cart`, `Fill UK Delivery Address`, `Pay By Bank Wire And Place Order`. The keywords live in
`resources/*.resource` files, which play the role of page objects: the CSS selectors are written once, in one place,
and the tests only speak the language of the business.

**Three libraries, three layers.**
- **Browser library** (based on Playwright) drives Chromium for the storefront and the back office.
- **RequestsLibrary** calls the PrestaShop webservice (REST API) and checks HTTP redirects.
- **DatabaseLibrary** with **PyMySQL** runs SQL queries on the shop database (MariaDB, compatible with MySQL).

**The database is the referee.** Most tests do something in the UI or the API, then read the tables to prove what
was really stored. Expected values are read from the database too (prices, tax rates, settings), so the tests stay
right if the demo data changes.

**Parameterised queries.** Values are never glued into the SQL text: `WHERE email = %s` with the value passed
separately. It is the protection against SQL injection that real applications must use, and it also avoids problems
with quotes in product names.

**Test data and settings through SQL, always cleaned up.** Vouchers, API keys, stock levels, carrier zones and shop
settings are created directly in the database before a test and removed after it, in a `[Teardown]` or a
`TRY / FINALLY` block, so a failed test never leaves the shop in a strange state.

**Isolation.** One browser per suite, and a new browser *context* per test: like a new private window, with no
cookie, no cart and nobody logged in.

**A private shop for every run.** `docker-compose.yml` starts PrestaShop 8.2.9 and MariaDB 10.11. On first start the
container installs the shop by itself (country United Kingdom, currency GBP, English), with the demo products,
customer and orders. In CI this happens for every run: the data is always the same.

**Small Python library.** `libraries/ShopLibrary.py` turns Python functions into keywords: reading a price such as
`£14.28`, adding VAT with `Decimal` (exact money arithmetic, no `0.1 + 0.2` rounding error), creating unique e-mails
and voucher codes, checking that a list is sorted.

**Top-level suite.** `tests/__init__.robot` runs once before everything: it waits until the shop answers, opens the
database connection and switches e-mails off (`PS_MAIL_METHOD = 3`), because a test environment has no mail server.

---

## 2. Catalog (`01_catalog.robot`)

**TC-C01 – Home page shows as many popular products as configured** – *smoke, sql*
The "Popular products" block shows the products of one category, limited by a setting. The test reads both values in
`ps_configuration` (`HOME_FEATURED_CAT`, `HOME_FEATURED_NBR`), counts the active products of that category, and
expects the smaller number of tiles on the page (8).

**TC-C02 – Category page counts the same products as the database** – *sql*
"There are 11 products" in *Accessories* is compared with a query on `ps_category_product`. Sub-categories count too:
the query uses the *nested set* columns (`nleft`, `nright`) to find every category inside Accessories.

**TC-C03 – Search returns only products whose name contains the word** – *smoke, sql*
Types "mug" in the header search box. The number of results must equal a `LIKE '%mug%'` query on product names,
and every title must contain "mug".

**TC-C04 – Search with fuzzy matching disabled finds nothing for an unknown word** – *sql*
Switches `PS_SEARCH_FUZZY` off in the database, searches "qwerty" and expects "No matches were found".
The setting is restored in the teardown. This is the correct behaviour that DEFECT-1 compares with.

**TC-C05 and TC-C06 – Sorting** – price low to high, name Z to A. The test opens the sort menu like a customer,
reads all prices or names, and checks the order (prices are compared as money, names case-insensitively).

**TC-C07 – Product page price includes UK VAT** – *data-driven, smoke, sql*
For four products: displayed price = price excl. tax from `ps_product_shop` × (1 + rate). The rate is not
hard-coded: a 4-table join follows the tax chain *product → tax rules group → rule for the UK → tax rate* (20 %).
*Why it matters:* a wrong price is the most visible and costly bug in a shop.

**TC-C08 – Out-of-stock product cannot be added to the cart** – *sql*
Sets the stock of a mug to 0 in `ps_stock_available`, then checks the product page shows "Out-of-Stock" and a
disabled "Add to cart" button. The stock is restored in a `FINALLY` block.

## 3. Customer account (`02_customer_account.robot`)

**TC-A01 – New customer registration is stored correctly in the database** – *smoke, sql*
Registers through the form, checks the customer is logged in, then reads the `ps_customer` row: first name, last name,
active account, social title, not a guest.

**TC-A02 – Password is stored as a bcrypt hash, never in clear text** – *security, sql*
The `passwd` column must match the bcrypt format (`$2y$10$` + 53 characters) and must not contain the typed password.

**TC-A03 – Registration with an e-mail already in use is refused** – *negative, sql*
Uses the demo customer's e-mail: error message, nobody logged in, and still exactly one row with this e-mail.

**TC-A04 – Demo customer can log in and log out** – *smoke*

**TC-A05 – Login is refused with wrong credentials** – *data-driven, negative, security*
Three cases: wrong password, unknown e-mail, e-mail in upper case with a wrong password. The message must always be
"Authentication failed.": a different message for an unknown e-mail would tell an attacker which addresses have an
account.

**TC-A06 – Each login is recorded in the connections table** – *sql*
Counts the rows of `ps_connections` linked to the customer (through `ps_guest`) before and after a login: one more.
This is what the back office shows as the customer's last visit.

## 4. Cart and checkout (`03_cart_and_checkout.robot`)

Before this suite, a carrier is linked to the UK zone with SQL (see DEFECT-2: a fresh UK shop has none), and the link
is removed at the end.

**TC-K01 – Cart total is the sum of quantity × unit price including VAT** – *smoke, sql*
2 mugs + 3 notebooks. Expected unit prices come from the database (price + VAT), the products subtotal must be
2 × mug + 3 × notebook, and the cart icon must show 5 items.

**TC-K02 – Removing the last product empties the cart** – *smoke*

**TC-K03 – Percentage voucher created in the database is applied in the cart** – *sql*
Inserts a 10 % voucher in `ps_cart_rule` and `ps_cart_rule_lang`, applies its code in the cart, then checks the
discount line (−10 % of the subtotal) and the total (subtotal − discount + shipping). The voucher is deleted after.

**TC-K04 – Invalid voucher code is rejected** – *negative*
Error message "does not exist", and the total does not change.

**TC-K05 – Guest checkout creates the order exactly as shown to the customer** – *smoke, sql, e2e*
The full journey: 2 mugs → checkout → new customer → UK address → carrier → bank wire → terms → "Place order".
The order reference is read on the confirmation page, then the database must hold:
- one order with this reference, with the **same total** and the **same shipping cost** as displayed;
- the status "Awaiting bank wire payment" and the bank wire payment module (`ps_wirepayment`);
- the right customer, and a delivery address in the UK;
- one order line: the mug, quantity 2;
- the mug stock **decreased by 2**.

*Why it matters:* this is the money path of the shop. The test proves that what the customer accepted is what the
merchant will process.

**TC-K06 – Shipping cost shown at checkout matches the carrier price grid** – *sql*
Displayed shipping = (price of the carrier range in `ps_delivery` + handling fee `PS_SHIPPING_HANDLING`) + 20 % VAT.

## 5. Back office (`04_back_office.robot`)

**TC-B01 – Employee logs in to the back office** – *smoke*

**TC-B02 – Back office login is refused with a wrong password** – *negative, security*

**TC-B03 – Order, product and customer grids count the same rows as the database** – *smoke, sql*
The number in each grid title ("Orders (6)") is compared with a `COUNT(*)` query, for three grids.

**TC-B04 – Searching an order by reference shows the stored customer and total** – *sql*
Filters the order grid on a reference read in the database; the row must show the customer's name and total.

**TC-B05 – Changing an order status in the back office writes the order history** – *sql*
Finds an order waiting for a bank wire, opens it and sets "Payment accepted". The database must show the new
`current_state` in `ps_orders` and a new row in `ps_order_history`.

**TC-B06 – Disabling a product in the back office removes it from the shop** – *sql*
Turns off the status switch of a product in the catalog grid. The database must say `active = 0`, and the old product
URL must answer with a permanent redirect (HTTP 301) to its category, as set in `redirect_type`. The product is
re-enabled at the end.

## 6. Webservice API (`05_webservice_api.robot`)

The suite creates its own API key in the database (`ps_webservice_account`, `ps_webservice_permission`), with read
access to products, customers and orders only, switches the webservice on, and deletes everything at the end.

**TC-W01 to TC-W04 – Authentication and permissions** – *security, negative*
No key → 401; a random key → 401; a resource the key has no permission for (employees) → 401; the key disabled in the
database → 401.

**TC-W05 – Product list has as many products as the database** – *smoke, sql*

**TC-W06 – Product details match the database** – *data-driven, sql* – name, reference, price and status of three products.

**TC-W07 – Customer can be found by e-mail with a filter** – *sql* – `filter[email]=[...]` and `display=[...]`.

**TC-W08 – Order details match the database** – *sql* – reference, total, customer and number of order lines.

**TC-W09 – Unknown product id returns 404** – *negative*

## 7. Database integrity (`06_database_integrity.robot`)

Pure SQL tests, with no browser. They run after the other suites, so they also check the data created by the tests.
Each query looks for **bad rows**, and the test passes when there is none (the bad rows are shown if it fails).

| Test | What the query looks for |
|---|---|
| TC-D01 | Default country, currency and language are GB, GBP and en (data-driven) |
| TC-D02 | Products without a name in an active language |
| TC-D03 | Products without a stock row |
| TC-D04 | Negative stock |
| TC-D05 | Orders pointing to a missing customer, address, carrier, currency or cart (data-driven, `LEFT JOIN ... IS NULL`) |
| TC-D06 | Orders whose total ≠ products + shipping + wrapping − discounts |
| TC-D07 | Orders whose products total ≠ sum of their lines (`GROUP BY ... HAVING`) |
| TC-D08 | Orders whose status is not the last one of their history (correlated sub-query) |
| TC-D09 | Duplicated customer e-mails |
| TC-D10 | Passwords not hashed with bcrypt |
| TC-D11 | Categories outside the interval of their parent (nested set) |

---

## 8. Defects found (`07_known_defects.robot`)

These are **characterization tests**: they assert the current, faulty behaviour and pass while the defect exists.
If PrestaShop fixes a defect, its test fails with the message "Defect seems fixed": it is then replaced by a normal test.

**DEFECT-1 – Search returns unrelated products for a word that no product contains**
- *Expected:* searching "qwerty" shows "No matches were found".
- *Actual:* 7 products are listed, none containing the word. The query on `ps_search_word` proves the word is in no
  product. The fuzzy search (on by default) keeps relaxing the word until something matches.
- *Impact:* customers get irrelevant results instead of a clear "no result"; site search analytics are distorted.
- TC-C04 shows that switching fuzzy search off gives the expected behaviour.

**DEFECT-2 – No carrier delivers the United Kingdom on a fresh UK installation**
- *Expected:* a shop installed for the UK (`PS_COUNTRY=GB`) can ship to the UK.
- *Actual:* the demo carriers are linked to the zone "Europe" only, while the UK belongs to "Europe (non-EU)"
  (`ps_carrier_zone`). A customer with a UK address gets "no carriers available for your delivery address".

**DEFECT-3 – Customers outside the UK cannot pay**
- *Expected:* the demo customer, whose address is in France, can pay an order that can be shipped to France.
- *Actual:* the installer enables bank wire and cheque for the shop country only (`ps_module_country`). The carrier
  step works, then the payment step says "no payment method available".
- *Together with DEFECT-2:* on a fresh UK installation **nobody can place an order**: UK customers have no carrier,
  other customers have no payment method. Found by trying to write the checkout test, then confirmed with SQL.

**DEFECT-4 – Customer API returns password hashes and reset tokens** – *security*
- *Expected:* an API key allowed to read customers gets their contact data, not their secrets.
- *Actual:* `/api/customers?display=full` returns `passwd` (the bcrypt hash, identical to the database),
  `secure_key` and `reset_password_token`.
- *Impact:* a leaked integration key (ERP, CRM, marketing tool) would expose every password hash for offline cracking.

---

## 9. Test reports

Robot Framework writes its own reports, published on GitHub Pages after every run on `main`:

- **report.html** – the overview: statistics by suite and **by tag** (how many `smoke`, `sql`, `security` tests passed),
  duration, and the list of tests with their documentation.
- **log.html** – the detailed log: every keyword with its arguments, every SQL query with the rows returned (shown as
  tables), every API call, and a screenshot of the page when a UI test fails.
- **xunit.xml** – the same results in JUnit/xUnit format, for CI tools.

Run metadata (shop version, link to the GitHub Actions run) is shown at the top of the report.

---

## 10. Problems met and how they were solved

**The Docker image could not be pulled in the development sandbox.** The sandbox had no access to Docker Hub.
→ The same PrestaShop 8.2.9 release was installed natively (Apache, PHP, MariaDB) from the official GitHub release,
with the same command-line installer the Docker image uses. Every test was written and run against this shop
before being pushed; CI uses the Docker image.

**The first CI run: 45 passed, 5 failed – the Docker shop was in euros.** TC-D01 reported
"PS_CURRENCY_DEFAULT points to EUR", and the shipping cost had no VAT. The container had been started with
`PS_COUNTRY: GB`, as in the image documentation. Reading the installer code showed why: it loads the localization pack
`localization/<country>.xml`, and on Linux file names are case-sensitive. `GB.xml` does not exist (the file is
`gb.xml`), so the installer silently fell back to `default.xml`: euro, no UK tax rules. → `PS_COUNTRY: gb` in
`docker-compose.yml`. The installation-settings test (TC-D01) is what pointed straight at the cause.

**Second CI run: the shop never "started".** With `gb`, the installation succeeded but the wait loop gave up after
10 minutes: the home page answered `302` instead of `200`. The UK localization pack adds a second language
("gb", British English); with two active languages PrestaShop puts the language in every URL and redirects `/` to `/en/`.
The issue was reproduced locally by adding a second language, then fixed in two places: the wait loop follows redirects
(`curl -L`), and the top-level suite keeps only the default language during the run (and re-enables the others at the end).

**The payment name depends on the language pack.** Locally the order said "Wire payment"; in Docker, where the official
English language pack is downloaded, "Bank transfer". → TC-K05 checks the technical module name (`ps_wirepayment`),
which never changes with translations.

**Multi-line SQL broke the keywords.** In Robot Framework, `...` continues the *list of arguments*, not the text:
the second line of a query became the first query parameter ("not all arguments converted during string formatting").
→ Long queries are built with `VAR ${sql} ...`, which joins the lines into one string, then passed as one argument.

**Nobody could complete an order on the fresh shop.** The first checkout attempt with the French demo customer found
no payment method; with a UK address, no carrier. Reading `ps_module_country` and `ps_carrier_zone` explained both
(DEFECT-2 and DEFECT-3). → The checkout suite links a carrier to the UK zone with SQL in its setup and removes it in
its teardown; the defects are documented by their own tests.

**Text typed in the address form disappeared.** Choosing the country sends an AJAX request that redraws the whole
form; fields typed during that time were lost, and the test failed one time out of two. → The keyword
`Select Address Country` waits for the AJAX answer (`Promise To Wait For Response`), for the old form to disappear
and for the network to be idle before typing. Three runs in a row then passed.

**The shipping cost was £2.40 more than expected.** The test expected 5.00 + 20 % = 6.00 and the shop showed 8.40.
Reading the configuration revealed a handling fee (`PS_SHIPPING_HANDLING` = 2) added for carriers with
`shipping_handling` on. → The expected value is now (grid + handling) × 1.2. This is the white-box value of SQL:
the test now documents the real pricing rule.

**A setting change had no effect.** `UPDATE ps_configuration ... WHERE name = 'PS_WEBSERVICE'` changed nothing: the row
does not exist until the setting is saved once in the back office. → `Set Configuration Value` inserts the row when it
is missing. Similar trap: an SQL-inserted voucher was invisible until `PS_CART_RULE_FEATURE_ACTIVE` was set to 1, which
the back office does silently when the first voucher is created.

**The status change showed an error although it worked.** After "Update status", the back office displayed
"An error occurred... or we were unable to send an email", but the database showed the new status and an invoice.
The test environment has no mail server. → E-mails are switched off for the test run (`PS_MAIL_METHOD = 3`) in the
top-level suite, and restored at the end.

**A time check passed for the wrong reason.** The first version of TC-A06 checked that the last connection was less
than 120 seconds old with MySQL `NOW()`. PHP writes dates in the shop time zone (`PS_TIMEZONE` = Europe/Paris) while
the database clock is UTC: the "age" was −3600 seconds, and −3600 < 120 passed. → The test now counts rows before and
after the login. Lesson: always check that a passing test can fail.

**Back office filters were remembered between tests.** A grid filtered in one test still showed "Orders (1)" in the
next one: PrestaShop saves each employee's filters in `ps_admin_filter`. → `Reset Grid Filters` clears them before
every grid check, and again in the teardown.

**Back office pages cannot be opened by URL.** Every URL contains a security token. → Pages are opened by following
the links of the side menu, which carry a valid token.

**Strict mode violations.** Like WebdriverIO, the Browser library refuses a selector that matches two elements
(`#cart-subtotal-shipping .value` matched a price and an empty label). → More precise selectors (`span.value`).
The order status list is a *select2* widget hiding the real `<select>`: it is changed with JavaScript, which also
enables the "Update status" button.

---

## 11. CI/CD

The GitHub Actions workflow (`.github/workflows/robot-tests.yml`) runs on every push to `main`, on pull requests, every
weekday morning and on demand. Changes to documentation only (`*.md`, `docs/`) do not start it.

1. **Lint** – Robocop checks the test code (rules, naming, line length) and its formatting.
2. **Tests** – `docker compose up` starts PrestaShop and MariaDB; Python, the libraries and Chromium are installed;
   `robot --dryrun` checks every keyword and argument without running anything; the job waits for the automatic
   installation of the shop; then the 50 tests run. The shop logs are printed if a test fails.
3. **Publish reports** – report.html and log.html are published on GitHub Pages
   ([amineadmane.fr/robotframework-prestashop](http://amineadmane.fr/robotframework-prestashop/)), even when a test
   fails, so the failure can be analysed.
