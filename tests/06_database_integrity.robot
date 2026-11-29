*** Settings ***
Documentation    Pure SQL checks of the data stored by PrestaShop: no browser, no API.
...              They run after the UI suites, so they also check the orders and customers
...              created by the tests themselves.

Resource         ../resources/database.resource

Test Tags        sql    data-integrity


*** Test Cases ***
TC-D01 Shop is installed with the expected country, currency and language
    [Documentation]    The parameters given to the Docker container (PS_COUNTRY, PS_LANGUAGE) are really applied.
    [Tags]    smoke
    [Template]    Default Setting Should Point To
    # setting    table    id column    expected iso code
    PS_COUNTRY_DEFAULT    ps_country    id_country    GB
    PS_CURRENCY_DEFAULT    ps_currency    id_currency    GBP
    PS_LANG_DEFAULT    ps_lang    id_lang    en

TC-D02 Every product has a name in every active language
    VAR    ${sql}    SELECT p.id_product, l.iso_code FROM ps_product p CROSS JOIN ps_lang l
    ...    LEFT JOIN ps_product_lang pl ON pl.id_product = p.id_product AND pl.id_lang = l.id_lang AND pl.id_shop = 1
    ...    WHERE l.active = 1 AND (pl.id_product IS NULL OR pl.name = '')
    Query Should Return No Row    ${sql}    Products without a name

TC-D03 Every product has a stock row
    VAR    ${sql}    SELECT p.id_product FROM ps_product p
    ...    LEFT JOIN ps_stock_available s ON s.id_product = p.id_product AND s.id_product_attribute = 0
    ...    WHERE s.id_stock_available IS NULL
    Query Should Return No Row    ${sql}    Products without stock information

TC-D04 No negative stock
    Query Should Return No Row    SELECT id_product, quantity FROM ps_stock_available WHERE quantity < 0
    ...    Negative stock

TC-D05 Orders never point to a missing record
    [Documentation]    Data-driven orphan check: each foreign key of ps_orders must exist in its table.
    [Template]    Orders Should Have No Orphan
    id_customer    ps_customer    id_customer
    id_address_delivery    ps_address    id_address
    id_address_invoice    ps_address    id_address
    id_carrier    ps_carrier    id_carrier
    id_currency    ps_currency    id_currency
    id_cart    ps_cart    id_cart

TC-D06 Order total = products + shipping + wrapping - discounts
    [Tags]    price
    VAR    ${sql}    SELECT id_order, total_paid_tax_incl FROM ps_orders
    ...    WHERE ABS(total_paid_tax_incl - (total_products_wt + total_shipping_tax_incl
    ...    + total_wrapping_tax_incl - total_discounts_tax_incl)) > 0.01
    Query Should Return No Row    ${sql}    Orders whose total does not add up

TC-D07 Order products total = sum of its order lines
    [Tags]    price
    VAR    ${sql}    SELECT o.id_order FROM ps_orders o JOIN ps_order_detail d ON d.id_order = o.id_order
    ...    GROUP BY o.id_order, o.total_products_wt
    ...    HAVING ABS(o.total_products_wt - SUM(d.total_price_tax_incl)) > 0.01
    Query Should Return No Row    ${sql}    Orders whose lines do not add up

TC-D08 Order current status is the last status of its history
    VAR    ${sql}    SELECT o.id_order FROM ps_orders o WHERE o.current_state <> (
    ...    SELECT h.id_order_state FROM ps_order_history h WHERE h.id_order = o.id_order
    ...    ORDER BY h.date_add DESC, h.id_order_history DESC LIMIT 1)
    Query Should Return No Row    ${sql}    Orders whose status differs from their history

TC-D09 Customer e-mail addresses are unique
    [Tags]    security
    VAR    ${sql}    SELECT email, COUNT(*) FROM ps_customer WHERE deleted = 0 AND is_guest = 0
    ...    GROUP BY email HAVING COUNT(*) > 1
    Query Should Return No Row    ${sql}    Duplicated customer accounts

TC-D10 No customer password is stored in clear text
    [Tags]    security
    Query Should Return No Row    SELECT id_customer, email FROM ps_customer WHERE passwd NOT LIKE '$2y$%'
    ...    Passwords not hashed with bcrypt

TC-D11 Category tree is consistent
    [Documentation]    PrestaShop stores categories as a "nested set" (nleft / nright numbers).
    ...    Each category must sit inside the interval of its parent.
    VAR    ${sql}    SELECT c.id_category FROM ps_category c JOIN ps_category p ON p.id_category = c.id_parent
    ...    WHERE c.id_parent > 0 AND NOT (c.nleft > p.nleft AND c.nright < p.nright)
    Query Should Return No Row    ${sql}    Categories outside their parent


*** Keywords ***
Default Setting Should Point To
    [Arguments]    ${setting}    ${table}    ${id_column}    ${expected_iso_code}
    ${id}=    Get Configuration Value    ${setting}
    ${iso_code}=    Get Single Value    SELECT iso_code FROM ${table} WHERE ${id_column} = %s    ${id}
    Should Be Equal    ${iso_code}    ${expected_iso_code}    ${setting} points to ${iso_code}

Query Should Return No Row
    [Arguments]    ${sql}    ${problem}
    ${rows}=    Query    ${sql}
    Should Be Empty    ${rows}    ${problem}: ${rows}

Orders Should Have No Orphan
    [Arguments]    ${column}    ${table}    ${key}
    VAR    ${sql}    SELECT o.id_order FROM ps_orders o LEFT JOIN ${table} t ON t.${key} = o.${column}
    ...    WHERE t.${key} IS NULL
    Query Should Return No Row    ${sql}    Orders with a missing ${table} (${column})
