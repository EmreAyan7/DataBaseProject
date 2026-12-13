<?php
/*
 * CSE 301 Database Management - Fall 2026 - Group02 - Hotel Chain Reservation System
 * Emre Ayan 230610049, Duha Tutal 230610012, Kerem Bilginer 230610014,
 * Emirhan Coban 230610001, Kardelen Bayraktar 230610053
 */
require_once __DIR__ . '/includes/layout.php';
require_role();
$id = (int)($_GET['id'] ?? 0);

// The procedure returns nothing if the reservation is outside the caller's scope.
function load_reservation(int $id): ?array
{
    $rows = call('sp_reservation_detail', [$id,
        role() === 'guest' ? user()['id'] : null,
        role() === 'receptionist' ? user()['hotel_id'] : null]);
    return $rows[0] ?? null;
}

$r = load_reservation($id);
if (!$r) { http_response_code(404); page_start('Reservation not found'); page_end(); exit; }

$isDesk = role() === 'receptionist';
$canEdit = role() !== 'admin';

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $do = $_POST['do'] ?? '';
    $allowed = ['guest' => ['service', 'dates', 'cancel', 'add_room', 'remove_room', 'review'],
                'receptionist' => ['service', 'dates', 'cancel', 'add_room', 'remove_room', 'payment', 'checkin', 'checkout']];
    if (!in_array($do, $allowed[role()] ?? [], true)) { http_response_code(403); exit('403 - not allowed.'); }
    run_action(function () use ($do, $id) {
        switch ($do) {
            case 'service':
                call('sp_service_order', [$id, (int)$_POST['service_id'], (int)$_POST['qty'], $_POST['date']]);
                return 'Service ordered. The total was updated by a trigger.';
            case 'payment':
                call('sp_payment_record', [$id, (float)$_POST['amount'], $_POST['method']]);
                return 'Payment of ' . money($_POST['amount']) . ' recorded.';
            case 'checkin':
                call('sp_reservation_checkin', [$id, user()['id']]);
                return 'Guest checked in. The room status was set to occupied.';
            case 'checkout':
                call('sp_reservation_checkout', [$id, user()['id']]);
                return 'Guest checked out. The room status was set to available.';
            case 'cancel':
                call('sp_reservation_cancel', [$id]);
                return 'Reservation cancelled.';
            case 'dates':
                call('sp_reservation_change_dates', [$id, $_POST['in'], $_POST['out']]);
                return 'Dates changed. The total was recalculated by a trigger.';
            case 'add_room':
                call('sp_reservation_add_room', [$id, (int)$_POST['room_id']]);
                return 'Room added to the reservation.';
            case 'remove_room':
                call('sp_reservation_remove_room', [$id, (int)$_POST['room_id']]);
                return 'Room removed from the reservation.';
            default:
                call('sp_review_submit', [$id, (int)$_POST['rating'], trim($_POST['comment'] ?? '')]);
                return 'Thank you, your review was saved.';
        }
    }, "reservation.php?id=$id");
}

function form(string $do, string $body, string $button, string $class = 'row'): string
{
    return "<form method=\"post\" class=\"$class\">" . csrf_field() . "<input type=\"hidden\" name=\"do\" value=\"$do\">"
        . $body . "<button>$button</button></form>";
}

$open = in_array($r['status'], ['confirmed', 'checked_in'], true);
$balance = $r['total_amount'] - $r['paid'];
page_start('Reservation #' . $r['reservation_id']);
?>
<div class="cards">
  <div class="card"><small>Status</small><b><?= badge($r['status']) ?></b>Handled by: <?= e($r['handled_by'] ?? 'not yet (online)') ?></div>
  <div class="card"><small>Guest</small><b><?= e($r['guest_name']) ?></b><?= e($r['email']) ?></div>
  <div class="card"><small>Stay</small><b><?= e($r['check_in']) ?> &rarr; <?= e($r['check_out']) ?></b><?= e($r['hotel_name']) ?></div>
  <div class="card"><small>Total / Paid / Balance</small><b><?= money($r['total_amount']) ?></b>Paid <?= money($r['paid']) ?> &middot; Balance <?= money($balance) ?></div>
</div>
<?php
if ($isDesk && $r['status'] === 'confirmed') echo form('checkin', '', 'Check in', 'inline');
if ($isDesk && $r['status'] === 'checked_in') echo form('checkout', '', 'Check out', 'inline');
if ($canEdit && $r['status'] === 'confirmed') echo str_replace('<form ', '<form onsubmit="return confirm(\'Cancel this reservation?\')" ',
    form('cancel', '', 'Cancel reservation', 'inline danger'));

echo '<div class="cols"><div class="col"><h2>Rooms</h2>';
$rooms = call('sp_reservation_rooms', [$id]);
table($rooms, ['room_number' => 'Room', 'type_name' => 'Type', 'base_price' => 'Per night', 'status' => 'Room status'],
    $canEdit && $r['status'] === 'confirmed' && count($rooms) > 1
        ? fn($x) => form('remove_room', '<input type="hidden" name="room_id" value="' . (int)$x['room_id'] . '">', 'Remove', 'inline')
        : null);

if ($canEdit && $r['status'] === 'confirmed') {
    $options = '';
    foreach (call('sp_search_rooms', [$r['hotel_id'], $r['check_in'], $r['check_out'], 1]) as $x) {
        $options .= '<option value="' . (int)$x['room_id'] . '">' . e($x['room_number'] . ' - ' . $x['type_name'] . ' (' . $x['base_price'] . ')') . '</option>';
    }
    echo form('add_room', "<label>Another room <select name=\"room_id\">$options</select></label>", 'Add room');
    echo form('dates', '<label>Check-in <input type="date" name="in" value="' . e($r['check_in']) . '"></label>'
        . '<label>Check-out <input type="date" name="out" value="' . e($r['check_out']) . '"></label>', 'Change dates');
}

echo '</div><div class="col"><h2>Extra services</h2>';
table(call('sp_reservation_services', [$id]), ['service_name' => 'Service', 'price' => 'Unit price',
    'quantity' => 'Quantity', 'line_total' => 'Line total', 'order_date' => 'Date']);
if ($canEdit && $open) {
    $options = '';
    foreach (call('sp_hotel_services', [$r['hotel_id']]) as $s) {
        $options .= '<option value="' . (int)$s['service_id'] . '">' . e($s['service_name'] . ' (' . $s['price'] . ')') . '</option>';
    }
    $day = min(max(date('Y-m-d'), $r['check_in']), $r['check_out']);
    echo form('service', "<label>Service <select name=\"service_id\">$options</select></label>"
        . '<label>Quantity <input type="number" name="qty" value="1" min="1"></label>'
        . '<label>Date <input type="date" name="date" value="' . $day . '" min="' . e($r['check_in']) . '" max="' . e($r['check_out']) . '"></label>', 'Order service');
}

echo '<h2>Payments</h2>';
table(call('sp_reservation_payments', [$id]), ['payment_id' => '#', 'amount' => 'Amount', 'method' => 'Method', 'payment_date' => 'Date']);
if ($isDesk && $r['status'] !== 'cancelled' && $balance > 0) {
    echo form('payment', '<label>Amount <input type="number" step="0.01" min="0.01" name="amount" value="' . number_format($balance, 2, '.', '') . '"></label>'
        . '<label>Method <select name="method"><option value="credit_card">Credit card</option><option value="debit_card">Debit card</option>'
        . '<option value="cash">Cash</option><option value="bank_transfer">Bank transfer</option></select></label>', 'Record payment');
}

if (role() === 'guest' && $r['status'] === 'completed') {
    echo '<h2>Review</h2>';
    if ($r['reviewed']) {
        echo '<p class="muted">You have already reviewed this stay.</p>';
    } else {
        echo form('review', '<label>Rating <select name="rating"><option>5</option><option>4</option><option>3</option><option>2</option><option>1</option></select></label>'
            . '<label class="grow">Comment <input name="comment" maxlength="500"></label>', 'Submit review');
    }
}
echo '</div></div>';
page_end();
