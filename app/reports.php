<?php
/*
 * CSE 301 Database Management - Fall 2026 - Group02 - Hotel Chain Reservation System
 * Emre Ayan 230610049, Duha Tutal 230610012, Kerem Bilginer 230610014,
 * Emirhan Coban 230610001, Kardelen Bayraktar 230610053
 */
require_once __DIR__ . '/includes/layout.php';
require_role('admin');
$tab = $_GET['tab'] ?? 'performance';
$size = 10;
$page = max(1, (int)($_GET['page'] ?? 1));
$offset = ($page - 1) * $size;

page_start('Reports');
echo '<p class="tabs">';
foreach (['performance' => 'Hotel performance', 'unpaid' => 'Unpaid balances', 'services' => 'Service sales', 'payments' => 'Payments'] as $k => $label) {
    echo '<a class="' . ($k === $tab ? 'on' : '') . "\" href=\"reports.php?tab=$k\">$label</a>";
}
echo '</p>';
if ($tab === 'unpaid') {
    $rows = call('sp_report_unpaid', [$size, $offset]);
    table($rows, ['reservation_id' => '#', 'guest_name' => 'Guest', 'hotel_name' => 'Hotel', 'status' => 'Status',
        'total_amount' => 'Total', 'paid' => 'Paid', 'balance' => 'Balance']);
    pager($page, count($rows), $size);
} elseif ($tab === 'services') {
    table(call('sp_report_service_sales', [20]), ['hotel_name' => 'Hotel', 'service_name' => 'Service',
        'orders' => 'Orders', 'units' => 'Units', 'revenue' => 'Revenue']);
} elseif ($tab === 'payments') {
    $rows = call('sp_report_payments', [$size, $offset]);
    table($rows, ['payment_id' => '#', 'payment_date' => 'Date', 'guest_name' => 'Guest', 'reservation_id' => 'Reservation',
        'method' => 'Method', 'amount' => 'Amount']);
    pager($page, count($rows), $size);
} else {
    $star = (int)($_GET['star'] ?? 4);
    echo '<form class="card row"><input type="hidden" name="tab" value="performance"><label>Minimum stars <select name="star">';
    foreach ([1, 2, 3, 4, 5] as $s) echo '<option' . ($s === $star ? ' selected' : '') . ">$s</option>";
    echo '</select></label><button>Run report</button></form>';
    $rows = call('sp_report_hotel_performance', [$star, $size, $offset]);
    if ($rows) {
        $top = array_slice($rows, 0, 5);
        $max = max(array_map(fn($r) => (float)$r['collected'], $top)) ?: 1;
        echo '<div class="card chart"><h2>Collected revenue (first ' . count($top) . ' hotels below)</h2>';
        foreach ($top as $r) {
            echo '<div class="bar"><span>' . e($r['hotel_name']) . '</span><div><i style="width:'
                . round((float)$r['collected'] / $max * 100, 1) . '%"></i></div><b>' . money($r['collected']) . '</b></div>';
        }
        echo '</div>';
    }
    table($rows, ['hotel_name' => 'Hotel', 'city' => 'City', 'star_rating' => 'Stars', 'total_rooms' => 'Rooms',
        'occupied_rooms' => 'Occupied', 'occupancy_pct' => 'Occupancy %', 'reservations' => 'Reservations',
        'billed' => 'Billed', 'collected' => 'Collected', 'avg_rating' => 'Avg rating', 'reviews' => 'Reviews']);
    pager($page, count($rows), $size);
}
page_end();
