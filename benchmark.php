<?php
/*
 * CSE 301 Database Management - Fall 2026 - Group02 - Data traffic efficiency study
 * Emre Ayan 230610049, Duha Tutal 230610012, Kerem Bilginer 230610014,
 * Emirhan Coban 230610001, Kardelen Bayraktar 230610053
 *
 * Run from a terminal:  php benchmark.php
 * For every variant it reports the rows received, the bytes sent by the server to this client
 * (difference of the session status variable Bytes_sent) and the median time of 30 runs.
 */
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
$c = require __DIR__ . '/app/includes/config.php';
mysqli_report(MYSQLI_REPORT_ERROR | MYSQLI_REPORT_STRICT);
$db = new mysqli($c['host'], $c['user'], $c['pass'], $c['name'], $c['port']);

function bytes_sent(mysqli $db): int
{
    return (int)$db->query("SHOW SESSION STATUS LIKE 'Bytes_sent'")->fetch_row()[1];
}

function run(mysqli $db, string $sql): int
{
    $rows = 0;
    $db->multi_query($sql);
    do {
        if ($res = $db->store_result()) { $rows += count($res->fetch_all()); $res->free(); }
    } while ($db->more_results() && $db->next_result());
    return $rows;
}

// Cost of reading the counter itself, subtracted from every measurement.
$a = bytes_sent($db); $overhead = bytes_sent($db) - $a;

$today = date('Y-m-d'); $later = date('Y-m-d', strtotime('+3 days'));
$cases = [
    'A0 reservations: all columns, all rows'      => 'CALL sp_eff_list_s0()',
    'A1 reservations: needed columns, all rows'   => 'CALL sp_eff_list_s1()',
    'A2 reservations: + WHERE hotel = 1'          => 'CALL sp_eff_list_s2(1)',
    'A3 reservations: + GROUP BY, LIMIT 20'       => 'CALL sp_reservation_list(NULL, 1, NULL, 20, 0)',
    'A4 reservations: all hotels, LIMIT 20'       => 'CALL sp_reservation_list(NULL, NULL, NULL, 20, 0)',
    'B0 hotel report: raw rows to PHP'            => 'CALL sp_eff_report_raw()',
    'B1 hotel report: GROUP BY in DB, all hotels' => 'CALL sp_report_hotel_performance(1, 100, 0)',
    'B2 hotel report: GROUP BY in DB, LIMIT 10'   => 'CALL sp_report_hotel_performance(1, 10, 0)',
    'C0 room search: raw tables to PHP'           => 'CALL sp_eff_search_raw()',
    'C1 room search: filtered in DB'              => "CALL sp_search_rooms(1, '$today', '$later', 2)",
];
printf("%-46s %8s %10s %10s\n", 'variant', 'rows', 'bytes', 'ms');
foreach ($cases as $name => $sql) {
    $before = bytes_sent($db);
    $rows = run($db, $sql);
    $bytes = bytes_sent($db) - $before - $overhead;
    $times = [];
    for ($i = 0; $i < 30; $i++) {
        $t = hrtime(true); run($db, $sql); $times[] = (hrtime(true) - $t) / 1e6;
    }
    sort($times);
    printf("%-46s %8d %10d %10.2f\n", $name, $rows, $bytes, ($times[14] + $times[15]) / 2);
}
