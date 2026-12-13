# Papa Georgios - local MySQL verify. RUN THIS YOURSELF in your own terminal.
# Usage (from repo root):  powershell -ExecutionPolicy Bypass -File demo\run_local_verify.ps1
# The password is prompted with hidden input, held only in memory for child
# mysql processes in this session (MYSQL_PWD), and cleared when the script ends.
# Nothing is written to disk except demo\test-output.txt (test log, no secrets).
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
Set-Location $repo

$mysql = (Get-Command mysql -ErrorAction SilentlyContinue).Source
if (-not $mysql) {
    $cand = Get-ChildItem 'C:\Program Files\MySQL\*\bin\mysql.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cand) { $mysql = $cand.FullName }
}
if (-not $mysql) { throw 'mysql.exe not found. Install MySQL 8 / add to PATH, or use Docker (demo/DEMO.md Option A).' }
Write-Output "Using: $mysql"

$secure = Read-Host 'MySQL root password (hidden, never saved or printed)' -AsSecureString
if ($secure.Length -eq 0) { throw 'Empty password - aborted. (Script does not support passwordless root.)' }
$plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
try {
    $env:MYSQL_PWD = $plain
    Write-Output '--- connection test ---'
    & $mysql -u root --batch --skip-column-names -e 'SELECT VERSION();'
    if (-not $?) { throw 'Connection failed. Check the password and that the MySQL service is running.' }

    $exists = & $mysql -u root --batch --skip-column-names -e "SELECT SCHEMA_NAME FROM INFORMATION_SCHEMA.SCHEMATA WHERE SCHEMA_NAME='pg_restaurant';"
    if ($exists) {
        Write-Output 'pg_restaurant already exists; the schema script cannot re-run over it.'
        $ans = Read-Host 'Type DROP to drop and rebuild pg_restaurant, or press Enter to abort'
        if ($ans -ne 'DROP') { throw 'Aborted - nothing changed. Rename/drop pg_restaurant yourself first if you want a rebuild.' }
        & $mysql -u root -e 'DROP SCHEMA pg_restaurant;'
        Write-Output 'Dropped pg_restaurant.'
    }

    function Run-SqlFile($label, $rel) {
        Write-Output "--- $label : $rel ---"
        & $env:ComSpec /c "`"$mysql`" -u root < `"$rel`""
        if (-not $?) { throw "$label failed (see errors above)." }
    }
    Write-Output '--- initial demo build (schema+views+seed) ---'
    Run-SqlFile 'schema' 'sql\Papa_Georgios.sql'
    Run-SqlFile 'views'  'demo\views.sql'
    Run-SqlFile 'seed'   'demo\seed_demo.sql'

    Write-Output '--- business-rule tests (61, clean-schema phase) ---'
    # The test file inserts its OWN fixtures (IDs 1..) and the schema script
    # hardcodes DB `pg_restaurant`, so tests need a CLEAN pg_restaurant.
    # Order: snapshot demo DB -> drop/rebuild -> tests -> drop/rebuild -> views+seed.
    $testPassed = $false
    foreach ($phase in @('tests', 'demo')) {
        Write-Output "--- phase: $phase ---"
        & $mysql -u root -e 'DROP SCHEMA IF EXISTS pg_restaurant;'
        if (-not $?) { throw "Could not drop pg_restaurant ($phase phase)." }
        & $env:ComSpec /c "`"$mysql`" -u root < `"sql\Papa_Georgios.sql`""
        if (-not $?) { throw "Schema build failed ($phase phase)." }
        if ($phase -eq 'tests') {
            & $env:ComSpec /c "`"$mysql`" -u root --batch --skip-column-names < `"tests\business_rule_tests.sql`" > `"demo\test-output.txt`" 2>&1"
            # Batch output is TAB-separated (n, test, expected, actual, result, detail);
            # a passing row ends its result column with PASS before any tab/detail.
            $raw    = Get-Content 'demo\test-output.txt' -Raw -ErrorAction SilentlyContinue
            $passes = ([regex]::Matches($raw, "(?m)^\d+\t[^\t]*\t[^\t]*\t[^\t]*\tPASS(\t|$)")).Count
            $fails  = ([regex]::Matches($raw, "(?m)^\d+\t[^\t]*\t[^\t]*\t[^\t]*\tFAIL(\t|$)")).Count
            Write-Output "Test results: PASS=$passes FAIL=$fails expected PASS=61 FAIL=0 (full log: demo\test-output.txt)"
            if ($passes -eq 61 -and $fails -eq 0) { $testPassed = $true }
            else { Get-Content 'demo\test-output.txt' -Tail 30 | ForEach-Object { Write-Output $_ } }
        } else {
            & $env:ComSpec /c "`"$mysql`" -u root < `"demo\views.sql`""
            if (-not $?) { throw 'views failed (demo phase).' }
            & $env:ComSpec /c "`"$mysql`" -u root < `"demo\seed_demo.sql`""
            if (-not $?) { throw 'seed failed (demo phase).' }
        }
    }
    if (-not $testPassed) { throw 'Business-rule tests did NOT pass 61/61 - see demo\test-output.txt (demo DB was still rebuilt+seeded).' }

    Write-Output '--- demo smoke checks ---'
    & $mysql -u root --batch -e "SELECT COUNT(*) AS orders, SUM(amount) AS paid FROM pg_restaurant.payment; SELECT supply_name, stock_quantity, reorder_threshold FROM pg_restaurant.v_open_stock_alerts;"
    Write-Output 'SUCCESS: schema + views + seed + 61 tests passed on your local MySQL.'
}
finally {
    Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
    $plain = $null; $secure = $null
    Write-Output 'MYSQL_PWD cleared.'
}
