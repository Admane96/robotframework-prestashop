*** Settings ***
Documentation     Back office (administration) seen by an employee, cross-checked with the database:
...               what the merchant sees and changes must be what MySQL stores.

Resource          ../resources/backoffice.resource
Resource          ../resources/storefront.resource
Resource          ../resources/database.resource

Suite Setup       Open Test Browser
Suite Teardown    Close Browser    ALL
Test Setup        Open Fresh Shop Context
Test Teardown     Close Test Context

Test Tags         backoffice    ui


*** Variables ***
${BO_LOGIN_ERROR}      The employee does not exist, or the password provided is incorrect.
${AWAITING_WIRE}       Awaiting bank wire payment
${PAYMENT_ACCEPTED}    Payment accepted


*** Test Cases ***
TC-B01 Employee logs in to the back office
    [Tags]    smoke
    Log In To Back Office
    Back Office Dashboard Should Be Displayed

TC-B02 Back office login is refused with a wrong password
    [Tags]    negative    security
    Log In To Back Office    password=not-the-password
    Get Text    id=error    contains    ${BO_LOGIN_ERROR}
    Get Url    contains    controller=AdminLogin

TC-B03 Order, product and customer grids count the same rows as the database
    [Documentation]    Data-driven: the number in each grid title is compared with a COUNT(*) query.
    [Tags]    smoke    sql
    Log In To Back Office
    Back Office Dashboard Should Be Displayed
    Grid Count Should Match Query    AdminOrders    SELECT COUNT(*) FROM ps_orders
    Grid Count Should Match Query    AdminProducts    SELECT COUNT(*) FROM ps_product
    Grid Count Should Match Query    AdminCustomers    SELECT COUNT(*) FROM ps_customer WHERE deleted = 0

TC-B04 Searching an order by reference shows the stored customer and total
    [Tags]    sql
    ${order}=    Query    SELECT reference, total_paid_tax_incl, id_customer FROM ps_orders ORDER BY id_order LIMIT 1
    ...    return_dict=True
    VAR    ${reference}    ${order}[0][reference]
    ${lastname}=    Get Single Value    SELECT lastname FROM ps_customer WHERE id_customer = %s
    ...    ${order}[0][id_customer]
    Log In To Back Office
    Open Back Office Page    AdminOrders
    Reset Grid Filters
    Filter Grid    order    reference    ${reference}
    Get Element Count    css=table#order_grid_table tbody tr    ==    1
    ${customer}=    Get Grid Cell    order    customer
    Should Contain    ${customer}    ${lastname.upper()}
    ${total}=    Get Grid Cell    order    total_paid_tax_incl
    ${displayed_total}=    Parse Price    ${total}
    Money Should Be Equal    ${displayed_total}    ${order}[0][total_paid_tax_incl]
    [Teardown]    Reset Filters And Close

TC-B05 Changing an order status in the back office writes the order history
    [Documentation]    An order waiting for a bank wire is set to "Payment accepted".
    ...    ps_orders.current_state must change and a new row must appear in ps_order_history.
    [Tags]    sql
    ${awaiting_id}=    Get Order State Id By Name    ${AWAITING_WIRE}
    ${accepted_id}=    Get Order State Id By Name    ${PAYMENT_ACCEPTED}
    ${id_order}=    Get Single Value
    ...    SELECT MAX(id_order) FROM ps_orders WHERE current_state = %s    ${awaiting_id}
    Should Not Be Equal    ${id_order}    ${None}    No order is waiting for a bank wire
    ${history_before}=    Get Single Value
    ...    SELECT COUNT(*) FROM ps_order_history WHERE id_order = %s    ${id_order}
    ${reference}=    Get Single Value    SELECT reference FROM ps_orders WHERE id_order = %s    ${id_order}
    Log In To Back Office
    Open Back Office Page    AdminOrders
    Reset Grid Filters
    Filter Grid    order    reference    ${reference}
    Open First Grid Row    order
    Get Text    id=orderTotal    matches    \\d
    Change Order Status    ${accepted_id}
    Check Query Result    SELECT current_state FROM ps_orders WHERE id_order = %s
    ...    ==    ${{ int($accepted_id) }}    parameters=${{ ($id_order,) }}
    Check Row Count    SELECT id_order_history FROM ps_order_history WHERE id_order = %s
    ...    >    ${history_before}    parameters=${{ ($id_order,) }}
    Check Row Count    SELECT id_order_history FROM ps_order_history WHERE id_order = %s AND id_order_state = %s
    ...    ==    1    parameters=${{ ($id_order, $accepted_id) }}
    [Teardown]    Reset Filters And Close

TC-B06 Disabling a product in the back office removes it from the shop
    [Documentation]    The status switch of the product grid is turned off.
    ...    The database must say active = 0 and the old product URL must redirect permanently (301)
    ...    to its default category, as set in ps_product_shop.redirect_type ("301-category").
    ...    The product is re-enabled with SQL at the end.
    [Tags]    sql    catalog
    ${id_product}=    Get Product Id By Name    Brown bear notebook
    Log In To Back Office
    Open Back Office Page    AdminProducts
    Reset Grid Filters
    Filter Grid    product    name    Brown bear notebook
    Get Element Count    css=table#product_grid_table tbody tr    ==    1
    Click    css=table#product_grid_table tbody tr >> nth=0 >> css=td.column-active .ps-switch
    Wait For Elements State    ${GROWL_SUCCESS}    visible
    Check Query Result    SELECT active FROM ps_product_shop WHERE id_product = %s AND id_shop = 1
    ...    ==    ${0}    parameters=${{ ($id_product,) }}
    VAR    ${sql}    SELECT CONCAT(cl.id_category, '-', cl.link_rewrite) FROM ps_product_shop ps
    ...    JOIN ps_category_lang cl ON cl.id_category = ps.id_category_default AND cl.id_lang = 1 AND cl.id_shop = 1
    ...    WHERE ps.id_product = %s AND ps.id_shop = 1
    ${category_slug}=    Get Single Value    ${sql}    ${id_product}
    ${response}=    GET    url=${SHOP_URL}/index.php
    ...    params=${{ {'id_product': $id_product, 'controller': 'product'} }}    expected_status=200
    ${redirect_codes}=    Evaluate    [r.status_code for r in $response.history]
    List Should Contain Value    ${redirect_codes}    ${301}    Redirects were ${redirect_codes}, no 301
    Should End With    ${response.url}    /${category_slug}
    [Teardown]    Re-enable Product And Close    ${id_product}


*** Keywords ***
Grid Count Should Match Query
    [Arguments]    ${tab}    ${sql}
    Open Back Office Page    ${tab}
    Reset Grid Filters
    ${displayed}=    Get Grid Total Count
    ${expected}=    Get Single Value    ${sql}
    Should Be Equal As Integers    ${displayed}    ${expected}
    ...    ${tab}: grid shows ${displayed}, database has ${expected}

Reset Filters And Close
    Run Keyword And Ignore Error    Reset Grid Filters
    Close Test Context

Re-enable Product And Close
    [Arguments]    ${id_product}
    Execute Sql String    UPDATE ps_product_shop SET active = 1 WHERE id_product = %s
    ...    parameters=${{ ($id_product,) }}
    Execute Sql String    UPDATE ps_product SET active = 1 WHERE id_product = %s
    ...    parameters=${{ ($id_product,) }}
    Reset Filters And Close
