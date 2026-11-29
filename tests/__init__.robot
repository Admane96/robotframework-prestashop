*** Settings ***
Documentation     Top-level suite: waits for the shop, opens the database connection once for all suites
...               and switches e-mails off (a test environment has no mail server).

Resource          ../resources/database.resource

Suite Setup       Prepare Test Run
Suite Teardown    Finish Test Run


*** Keywords ***
Prepare Test Run
    Wait Until Shop Is Ready
    Connect To Shop Database
    # PS_MAIL_METHOD = 3 means "never send e-mails". Without it, every action that e-mails the
    # customer (order status change...) ends with an error message although the action worked.
    ${mail_method}=    Get Configuration Value    PS_MAIL_METHOD
    VAR    ${ORIGINAL_MAIL_METHOD}    ${mail_method}    scope=SUITE
    Set Configuration Value    PS_MAIL_METHOD    3

Finish Test Run
    Run Keyword And Ignore Error    Set Configuration Value    PS_MAIL_METHOD    ${ORIGINAL_MAIL_METHOD}
    Disconnect From All Databases
