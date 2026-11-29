*** Settings ***
Documentation     Customer accounts: registration, login, logout and error messages.
...               After each UI action, the ps_customer table proves what was really stored.

Resource          ../resources/storefront.resource
Resource          ../resources/database.resource

Suite Setup       Open Test Browser
Suite Teardown    Close Browser    ALL
Test Setup        Open Fresh Shop Context
Test Teardown     Close Test Context

Test Tags         account    ui


*** Variables ***
${NEW_PASSWORD}    Robot-Framework-2026!
${AUTH_FAILED}     Authentication failed.


*** Test Cases ***
TC-A01 New customer registration is stored correctly in the database
    [Documentation]    Registers through the UI, then checks the ps_customer row column by column.
    [Tags]    smoke    sql
    ${email}=    Unique Email    register
    Register New Customer    Amine    Robot    ${email}    ${NEW_PASSWORD}
    Customer Should Be Logged In As    Amine Robot
    ${customer}=    Get Customer Row    ${email}
    Should Be Equal    ${customer}[firstname]    Amine
    Should Be Equal    ${customer}[lastname]    Robot
    Should Be Equal As Integers    ${customer}[active]    1
    Should Be Equal As Integers    ${customer}[id_gender]    2
    Should Be Equal As Integers    ${customer}[is_guest]    0

TC-A02 Password is stored as a bcrypt hash, never in clear text
    [Documentation]    Security check at database level: the passwd column must hold a bcrypt hash ($2y$...)
    ...    and must not contain the password typed by the customer.
    [Tags]    sql    security
    ${email}=    Unique Email    hash
    Register New Customer    Amine    Hash    ${email}    ${NEW_PASSWORD}
    Customer Should Be Logged In As    Amine Hash
    ${customer}=    Get Customer Row    ${email}
    Should Match Regexp    ${customer}[passwd]    ^\\$2y\\$\\d{2}\\$.{53}$
    Should Not Contain    ${customer}[passwd]    ${NEW_PASSWORD}

TC-A03 Registration with an e-mail already in use is refused
    [Tags]    negative    sql
    Register New Customer    Amine    Duplicate    ${DEMO_CUSTOMER_EMAIL}    ${NEW_PASSWORD}
    Get Text    css=#customer-form    contains    already used
    Customer Should Not Be Logged In
    Check Row Count    SELECT id_customer FROM ps_customer WHERE email = %s
    ...    ==    1    parameters=${{ ($DEMO_CUSTOMER_EMAIL,) }}

TC-A04 Demo customer can log in and log out
    [Tags]    smoke
    Log In As Customer    ${DEMO_CUSTOMER_EMAIL}    ${DEMO_CUSTOMER_PASSWORD}
    Customer Should Be Logged In As    John DOE
    Log Out Customer

TC-A05 Login is refused with wrong credentials
    [Documentation]    Data-driven negative tests. The message stays the same whatever is wrong,
    ...    so an attacker cannot learn which e-mail addresses have an account.
    [Tags]    negative    security
    [Template]    Login Should Fail With Message
    # email    password    expected message
    ${DEMO_CUSTOMER_EMAIL}    wrong-password    ${AUTH_FAILED}
    unknown.customer@example.com    ${DEMO_CUSTOMER_PASSWORD}    ${AUTH_FAILED}
    ${DEMO_CUSTOMER_EMAIL.upper()}    wrong-password    ${AUTH_FAILED}

TC-A06 Each login is recorded in the connections table
    [Documentation]    A successful login must add one row in ps_connections for the customer
    ...    (through ps_guest). This is what the back office shows as "Last visit".
    ...    Counting rows is used instead of comparing dates: PHP writes the dates in the shop time zone
    ...    (PS_TIMEZONE) while MySQL NOW() is in UTC. See "Problems met" in the docs.
    [Tags]    sql
    VAR    ${sql}    SELECT COUNT(*) FROM ps_connections co
    ...    JOIN ps_guest g ON g.id_guest = co.id_guest
    ...    JOIN ps_customer c ON c.id_customer = g.id_customer WHERE c.email = %s
    ${before}=    Get Single Value    ${sql}    ${DEMO_CUSTOMER_EMAIL}
    Log In As Customer    ${DEMO_CUSTOMER_EMAIL}    ${DEMO_CUSTOMER_PASSWORD}
    Customer Should Be Logged In As    John DOE
    Check Query Result    ${sql}    ==    ${before + 1}    parameters=${{ ($DEMO_CUSTOMER_EMAIL,) }}


*** Keywords ***
Login Should Fail With Message
    [Arguments]    ${email}    ${password}    ${message}
    Log In As Customer    ${email}    ${password}
    Get Text    ${FORM_ERROR}    ==    ${message}
    Customer Should Not Be Logged In
