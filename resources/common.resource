*** Settings ***
Documentation    Shared settings: libraries, environment variables and browser life cycle.
...              Every value below can be overridden from the command line,
...              for example: robot --variable SHOP_URL:http://shop.local tests

Library          Collections
Library          String
Library          Browser    timeout=15s    run_on_failure=Take Screenshot
Library          RequestsLibrary
Library          DatabaseLibrary
Library          ../libraries/ShopLibrary.py


*** Variables ***
# --- Shop under test (docker-compose.yml starts it on this address) ---
${SHOP_URL}                  http://localhost:8080
${ADMIN_DIR}                 admin-dev
${ADMIN_EMAIL}               demo@prestashop.com
${ADMIN_PASSWORD}            prestashop_demo

# --- Demo customer created by the PrestaShop installer ---
${DEMO_CUSTOMER_EMAIL}       pub@prestashop.com
${DEMO_CUSTOMER_PASSWORD}    123456789

# --- MySQL database of the shop ---
${DB_HOST}                   127.0.0.1
${DB_PORT}                   3306
${DB_NAME}                   prestashop
${DB_USER}                   root
${DB_PASSWORD}               admin

# --- Browser ---
${BROWSER}                   chromium
${HEADLESS}                  True
# Path to a locally installed Chrome. Leave empty to use the Playwright browser.
${CHROME_PATH}               ${EMPTY}

# --- Business constants of the demo shop ---
${CURRENCY_SIGN}             £
${UK_VAT_RATE}               20
${UK_COUNTRY_NAME}           United Kingdom


*** Keywords ***
Wait Until Shop Is Ready
    [Documentation]    The PrestaShop container installs itself on first start (several minutes).
    ...    Fail fast with a clear message instead of letting every test time out.
    Wait Until Keyword Succeeds    20x    15s    Shop Home Page Should Answer

Shop Home Page Should Answer
    ${response}=    GET    ${SHOP_URL}/    expected_status=200    timeout=30
    Should Contain    ${response.text}    prestashop    ignore_case=True

Connect To Shop Database
    Connect To Database    pymysql
    ...    db_name=${DB_NAME}
    ...    db_user=${DB_USER}
    ...    db_password=${DB_PASSWORD}
    ...    db_host=${DB_HOST}
    ...    db_port=${DB_PORT}

Open Test Browser
    [Documentation]    One browser per suite; every test then gets its own clean context (cookies, cart).
    IF    "${CHROME_PATH}"
        New Browser    ${BROWSER}    headless=${HEADLESS}    executablePath=${CHROME_PATH}
    ELSE
        New Browser    ${BROWSER}    headless=${HEADLESS}
    END

Open Fresh Shop Context
    [Documentation]    A new browser context is like a new private window: no cookie, no cart, nobody logged in.
    New Context    viewport={'width': 1440, 'height': 900}    locale=en-GB
    New Page    ${SHOP_URL}/

Close Test Context
    Close Context    CURRENT
