*** Settings ***
Documentation     PrestaShop webservice (REST API): authentication, permissions and data consistency.
...               Every value returned by the API is compared with the database.

Resource          ../resources/webservice.resource

Suite Setup       Create Test API Key
Suite Teardown    Remove Test API Key

Test Tags         api


*** Test Cases ***
TC-W01 Request without an API key is refused
    [Tags]    smoke    security    negative
    GET    ${API_URL}/products    expected_status=401

TC-W02 Request with an unknown API key is refused
    [Tags]    security    negative
    ${fake_key}=    Generate Webservice Key
    GET    ${API_URL}/products    auth=${{ ($fake_key, '') }}    expected_status=401

TC-W03 Key cannot read a resource it has no permission for
    [Documentation]    The test key may read products, customers and orders, not employees.
    [Tags]    security    negative
    Get From API    employees    expected_status=401

TC-W04 Disabled key is refused
    [Tags]    security    negative    sql
    Disable Webservice Key    ${API_KEY_ID}
    TRY
        Get From API    products    expected_status=401
    FINALLY
        Enable Webservice Key    ${API_KEY_ID}
    END

TC-W05 Product list has as many products as the database
    [Tags]    smoke    sql
    ${response}=    Get From API    products
    ${api_count}=    Get Length    ${response.json()}[products]
    ${db_count}=    Get Single Value    SELECT COUNT(*) FROM ps_product
    Should Be Equal As Integers    ${api_count}    ${db_count}

TC-W06 Product details match the database
    [Documentation]    Data-driven over several products: name, reference, price and status.
    [Tags]    sql
    [Template]    API Product Should Match Database
    Mug The best is yet to come
    Hummingbird printed t-shirt
    Mountain fox - Vector graphics

TC-W07 Customer can be found by e-mail with a filter
    [Tags]    sql
    ${response}=    Get From API    customers
    ...    filter[email]=[${DEMO_CUSTOMER_EMAIL}]    display=[id,firstname,lastname,email]
    VAR    ${customers}    ${response.json()}[customers]
    Length Should Be    ${customers}    1
    ${row}=    Get Customer Row    ${DEMO_CUSTOMER_EMAIL}
    Should Be Equal As Integers    ${customers}[0][id]    ${row}[id_customer]
    Should Be Equal    ${customers}[0][firstname]    ${row}[firstname]
    Should Be Equal    ${customers}[0][lastname]    ${row}[lastname]

TC-W08 Order details match the database
    [Documentation]    Totals, customer and number of order lines of the first order.
    [Tags]    sql
    VAR    ${sql}    SELECT id_order, reference, total_paid_tax_incl, id_customer FROM ps_orders
    ...    ORDER BY id_order LIMIT 1
    ${rows}=    Query    ${sql}    return_dict=True
    VAR    ${db_order}    ${rows}[0]
    ${response}=    Get From API    orders/${db_order}[id_order]
    VAR    ${order}    ${response.json()}[order]
    Should Be Equal    ${order}[reference]    ${db_order}[reference]
    Money Should Be Equal    ${order}[total_paid_tax_incl]    ${db_order}[total_paid_tax_incl]
    Should Be Equal As Integers    ${order}[id_customer]    ${db_order}[id_customer]
    ${db_lines}=    Get Single Value    SELECT COUNT(*) FROM ps_order_detail WHERE id_order = %s
    ...    ${db_order}[id_order]
    Length Should Be    ${order}[associations][order_rows]    ${db_lines}

TC-W09 Unknown product id returns 404
    [Tags]    negative
    Get From API    products/999999    expected_status=404


*** Keywords ***
Create Test API Key
    ${key}=    Generate Webservice Key
    ${id}=    Create Webservice Key    ${key}    products:GET    customers:GET    orders:GET
    VAR    ${API_KEY_ID}    ${id}    scope=SUITE
    Open API Session    ${key}

Remove Test API Key
    Delete Webservice Key    ${API_KEY_ID}
    Set Configuration Value    PS_WEBSERVICE    0
    Delete All Sessions

API Product Should Match Database
    [Arguments]    ${name}
    ${id_product}=    Get Product Id By Name    ${name}
    ${response}=    Get From API    products/${id_product}
    VAR    ${product}    ${response.json()}[product]
    VAR    ${sql}    SELECT p.reference, ps.price, ps.active FROM ps_product p
    ...    JOIN ps_product_shop ps ON ps.id_product = p.id_product AND ps.id_shop = 1 WHERE p.id_product = %s
    ${db}=    Query    ${sql}    parameters=${{ ($id_product,) }}    return_dict=True
    Should Be Equal    ${product}[name]    ${name}
    Should Be Equal    ${product}[reference]    ${db}[0][reference]
    Money Should Be Equal    ${product}[price]    ${db}[0][price]
    Should Be Equal As Integers    ${product}[active]    ${db}[0][active]
