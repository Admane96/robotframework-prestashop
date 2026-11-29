*** Settings ***
Documentation     Known defects found while writing this project (characterization tests).
...
...               Each test describes the CURRENT, faulty behaviour and passes while the defect is there.
...               If PrestaShop fixes it, the test turns red: that is the signal to replace it by a
...               normal test of the correct behaviour. Expected vs actual is in each documentation.
...
...               DEFECT-2 and DEFECT-3 together mean that, on a fresh PrestaShop installed for the
...               United Kingdom, nobody can complete an order.

Resource          ../resources/storefront.resource
Resource          ../resources/webservice.resource

Suite Setup       Open Test Browser
Suite Teardown    Close Browser    ALL
Test Setup        Open Fresh Shop Context
Test Teardown     Close Test Context

Test Tags         known-defect    sql


*** Test Cases ***
DEFECT-1 Search returns unrelated products for a word that no product contains
    [Documentation]    Expected: searching "qwerty" shows "No matches were found".
    ...    Actual: fuzzy search (PS_SEARCH_FUZZY, on by default) keeps relaxing the word
    ...    and lists products that have nothing to do with it. The database proves that
    ...    the word is in no product.
    [Tags]    search    ui
    Check Row Count    SELECT id_word FROM ps_search_word WHERE word = %s    ==    0
    ...    parameters=${{ ('qwerty',) }}
    Search Catalog For    qwerty
    ${titles}=    Get Product Titles On Page
    Should Not Be Empty    ${titles}    Defect seems fixed: no result anymore, replace this test
    FOR    ${title}    IN    @{titles}
        Should Not Contain    ${title}    qwerty    ignore_case=True
    END

DEFECT-2 No carrier delivers the United Kingdom on a fresh UK installation
    [Documentation]    Expected: a shop installed with PS_COUNTRY=GB can ship to its own country.
    ...    Actual: the demo carriers are linked to the "Europe" zone only, while the UK belongs to
    ...    "Europe (non-EU)". A customer with a UK address gets "no carriers available".
    [Tags]    checkout    ui
    ${uk_zone}=    Get Zone Id Of Country    GB
    ${carriers}=    Count Carriers Delivering Zone    ${uk_zone}
    Should Be Equal As Integers    ${carriers}    0    Defect seems fixed: the UK zone has a carrier
    ${email}=    Unique Email    nocarrier
    ${mug}=    Get Product Id By Name    Mug The best is yet to come
    Add Product To Cart    ${mug}
    Start Checkout
    Fill Personal Information As New Customer    Amine    NoCarrier    ${email}    ${EMPTY}
    Fill UK Address Without Checking The Next Step
    Get Text    css=#checkout-delivery-step    contains    no carriers available for your delivery address

DEFECT-3 Customers outside the UK cannot pay
    [Documentation]    Expected: the demo customer (address in France) can pay an order that can be shipped.
    ...    Actual: the installer enables bank wire and cheque for the shop country only
    ...    (ps_module_country). The carrier step works, then the payment step says
    ...    "no payment method available".
    [Tags]    checkout    ui
    VAR    ${sql}    SELECT DISTINCT c.iso_code FROM ps_module_country mc
    ...    JOIN ps_module m ON m.id_module = mc.id_module JOIN ps_country c ON c.id_country = mc.id_country
    ...    WHERE m.name IN ('ps_wirepayment', 'ps_checkpayment')
    ${rows}=    Query    ${sql}
    ${countries}=    Evaluate    [row[0] for row in $rows]
    Should Be Equal    ${countries}    ${{ ['GB'] }}    Defect seems fixed: payments allowed in ${countries}
    Log In As Customer    ${DEMO_CUSTOMER_EMAIL}    ${DEMO_CUSTOMER_PASSWORD}
    Customer Should Be Logged In As    John DOE
    ${mug}=    Get Product Id By Name    Mug The best is yet to come
    Add Product To Cart    ${mug}
    Start Checkout
    Click    css=#checkout-addresses-step button[name="confirm-addresses"]
    Current Checkout Step Should Be    checkout-delivery-step
    Click    css=#checkout-delivery-step button[name="confirmDeliveryOption"]
    Current Checkout Step Should Be    checkout-payment-step
    Get Text    css=#checkout-payment-step .payment-options    contains    no payment method available

DEFECT-4 Customer API returns password hashes and reset tokens
    [Documentation]    Expected: a key that can read customers gets their contact data, not their secrets.
    ...    Actual: /api/customers?display=full returns passwd (bcrypt hash), secure_key and
    ...    reset_password_token. A leaked integration key would leak every password hash.
    [Tags]    api    security
    ${key}=    Generate Webservice Key
    ${id}=    Create Webservice Key    ${key}    customers:GET
    TRY
        Open API Session    ${key}
        ${response}=    Get From API    customers
        ...    filter[email]=[${DEMO_CUSTOMER_EMAIL}]    display=full
        VAR    ${customer}    ${response.json()}[customers][0]
        ${row}=    Get Customer Row    ${DEMO_CUSTOMER_EMAIL}
        Dictionary Should Contain Key    ${customer}    passwd    Defect seems fixed: no passwd in the API
        Should Be Equal    ${customer}[passwd]    ${row}[passwd]
        Dictionary Should Contain Key    ${customer}    secure_key
        Dictionary Should Contain Key    ${customer}    reset_password_token
    FINALLY
        Delete Webservice Key    ${id}
        Set Configuration Value    PS_WEBSERVICE    0
    END


*** Keywords ***
Fill UK Address Without Checking The Next Step
    Select Address Country    ${UK_COUNTRY_NAME}
    Fill Text    css=#checkout-addresses-step input[name="address1"]    1 Test Street
    Fill Text    css=#checkout-addresses-step input[name="city"]    London
    Fill Text    css=#checkout-addresses-step input[name="postcode"]    SW1A 1AA
    Click    css=#checkout-addresses-step button[name="confirm-addresses"]
