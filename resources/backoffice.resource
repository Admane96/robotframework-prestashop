*** Settings ***
Documentation    Business keywords for the PrestaShop back office (administration).
...              Back office URLs carry a security token, so pages are always opened
...              through the links of the side menu, never by typing a URL.

Resource         common.resource


*** Variables ***
${BO_LOGIN_URL}     ${SHOP_URL}/${ADMIN_DIR}/
${BO_MENU}          css=nav.nav-bar
${GROWL_SUCCESS}    css=.growl.growl-notice


*** Keywords ***
Log In To Back Office
    [Arguments]    ${email}=${ADMIN_EMAIL}    ${password}=${ADMIN_PASSWORD}
    Go To    ${BO_LOGIN_URL}
    Fill Text    id=email    ${email}
    Fill Secret    id=passwd    $password
    Click    id=submit_login

Back Office Dashboard Should Be Displayed
    Wait For Elements State    ${BO_MENU}    visible    timeout=30s
    Get Title    contains    Dashboard

Open Back Office Page
    [Documentation]    Follows the menu link (with its token). ${tab} is the id of the menu entry:
    ...    AdminOrders, AdminProducts, AdminCustomers...
    [Arguments]    ${tab}
    Wait For Elements State    ${BO_MENU}    attached    timeout=30s
    ${href}=    Get Attribute    css=#subtab-${tab} > a    href
    Go To    ${SHOP_URL}${href}
    Wait For Elements State    css=.card-header-title    visible

Reset Grid Filters
    [Documentation]    The back office remembers the filters of each employee (table ps_admin_filter).
    ...    A filter left by a previous test would silently hide rows: always start from a clean grid.
    ${has_filters}=    Get Element Count    css=button.js-reset-search
    IF    ${has_filters} > 0
        Click    css=button.js-reset-search
        Wait For Elements State    css=button.js-reset-search    detached
    END

Get Grid Total Count
    [Documentation]    Reads the number in the grid title, for example "Orders (5)".
    ${title}=    Get Text    css=.card-header-title >> nth=0
    ${matches}=    Get Regexp Matches    ${title}    \\((\\d+)\\)    1
    Should Not Be Empty    ${matches}    No count in grid title "${title}"
    RETURN    ${{ int($matches[0]) }}

Filter Grid
    [Documentation]    Types a value in a column filter of a grid and runs the search.
    ...    ${grid} is the grid name (order, product, customer), ${column} the filter name.
    [Arguments]    ${grid}    ${column}    ${value}
    Fill Text    css=input[name="${grid}\[${column}\]"]    ${value}
    Click    css=button[name="${grid}\[actions\][search\]"]
    Wait For Elements State    css=button.js-reset-search    visible

Get Grid Cell
    [Arguments]    ${grid}    ${column}    ${row}=0
    ${text}=    Get Text    css=table#${grid}_grid_table tbody tr >> nth=${row} >> css=td.column-${column}
    RETURN    ${text.strip()}

Open First Grid Row
    [Arguments]    ${grid}    ${column}=reference
    Click    css=table#${grid}_grid_table tbody tr >> nth=0 >> css=td.column-${column}
    Wait For Load State    load

Change Order Status
    [Documentation]    The status list is a "select2" widget hiding the real <select>.
    ...    The real select is changed with JavaScript, which also enables the "Update status" button.
    [Arguments]    ${id_order_state}
    VAR    ${script}    (select) => { select.value = '${id_order_state}';
    ...    select.dispatchEvent(new Event('change', {bubbles: true})); }
    Evaluate JavaScript    id=update_order_status_action_input    ${script}
    Wait For Elements State    id=update_order_status_action_btn    enabled
    Click    id=update_order_status_action_btn
    Wait For Elements State    css=.alert-success >> text=Successful update    visible    timeout=30s
