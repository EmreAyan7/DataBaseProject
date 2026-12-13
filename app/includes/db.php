<?php
/*
 * CSE 301 Database Management - Fall 2026 - Group02 - Hotel Chain Reservation System
 * Emre Ayan 230610049, Duha Tutal 230610012, Kerem Bilginer 230610014,
 * Emirhan Coban 230610001, Kardelen Bayraktar 230610053
 */
// Every database access of the application goes through call(), i.e. through a stored procedure.
mysqli_report(MYSQLI_REPORT_ERROR | MYSQLI_REPORT_STRICT);

function db(): mysqli
{
    static $db = null;
    if ($db === null) {
        $c = require __DIR__ . '/config.php';
        $db = new mysqli($c['host'], $c['user'], $c['pass'], $c['name'], $c['port']);
        $db->set_charset('utf8mb4');
    }
    return $db;
}

/** Calls a stored procedure with bound parameters and returns the rows of its first result set. */
function call(string $procedure, array $params = []): array
{
    $marks = implode(',', array_fill(0, count($params), '?'));
    $stmt = db()->prepare("CALL $procedure($marks)");
    $stmt->execute($params);
    $result = $stmt->get_result();
    $rows = $result ? $result->fetch_all(MYSQLI_ASSOC) : [];
    while ($stmt->more_results()) {
        $stmt->next_result();
    }
    $stmt->close();
    return $rows;
}

/** Turns a database error into a message that can be shown to the user. */
function db_message(mysqli_sql_exception $e): string
{
    switch ($e->getCode()) {
        case 1644: return $e->getMessage();                         // SIGNAL in a trigger or procedure
        case 1062: return 'This record already exists (duplicate value).';
        case 1451: return 'This record is used by other records and cannot be deleted.';
        case 4025:
        case 3819: return 'A value is outside the allowed range.';   // CHECK constraint
        default:
            error_log($e->getMessage());
            return 'The database rejected the operation (error ' . $e->getCode() . ').';
    }
}
