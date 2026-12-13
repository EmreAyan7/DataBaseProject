<?php
/*
 * CSE 301 Database Management - Fall 2026 - Group02 - Hotel Chain Reservation System
 * Emre Ayan 230610049, Duha Tutal 230610012, Kerem Bilginer 230610014,
 * Emirhan Coban 230610001, Kardelen Bayraktar 230610053
 */
require_once __DIR__ . '/auth.php';

function page_start(string $title): void
{
    $u = user();
    echo '<!doctype html><html lang="en"><head><meta charset="utf-8">';
    echo '<meta name="viewport" content="width=device-width, initial-scale=1">';
    echo '<title>' . e($title) . ' - Hotel Chain</title><link rel="stylesheet" href="assets/style.css"></head>';
    $page = basename($_SERVER['SCRIPT_NAME'], '.php');
    echo '<body class="page-' . e($page) . ($u ? ' app' : ' guest-out') . '">';
    $current = $page === 'reservation' ? 'reservations.php' : "$page.php";
    echo '<nav><b>Hotel Chain<small>Reservation &middot; Group02</small></b>';
    if ($u) {
        $links = ['index.php' => 'Dashboard'];
        if (role() !== 'admin') $links['rooms.php'] = 'Search rooms';
        $links['reservations.php'] = 'Reservations';
        $links['reviews.php'] = 'Reviews';
        if (role() === 'admin') $links += ['reports.php' => 'Reports', 'admin.php' => 'Administration'];
    } else {
        $links = ['login.php' => 'Login', 'register.php' => 'Register'];
    }
    foreach ($links as $href => $label) {
        echo '<a' . ($href === $current ? ' class="on"' : '') . " href=\"$href\">$label</a>";
    }
    if ($u) {
        echo '<span class="who">' . e($u['name']) . ' (' . e($u['role']) . ')<a href="logout.php">Logout</a></span>';
    }
    echo '</nav><main><h1>' . e($title) . '</h1>';
    if (isset($_SESSION['flash'])) {
        [$type, $msg] = $_SESSION['flash'];
        unset($_SESSION['flash']);
        echo "<p class=\"msg $type\">" . e($msg) . '</p>';
    }
}

function page_end(): void { echo '</main></body></html>'; }

/** Readable form of a stored code such as checked_in or credit_card. */
function label($value): string { return ucfirst(str_replace('_', ' ', (string)$value)); }

function badge($status): string { return '<span class="badge ' . e($status) . '">' . e(label($status)) . '</span>'; }

const MONEY_COLUMNS = ['amount', 'total_amount', 'paid', 'balance', 'price', 'line_total', 'base_price',
    'stay_price', 'billed', 'collected', 'revenue', 'salary'];

/** HTML of one table cell, formatted according to its column. */
function cell(string $key, $value): string
{
    if ($value === null || $value === '') return '<td></td>';
    if (in_array($key, MONEY_COLUMNS, true)) return '<td class="num">' . money($value) . '</td>';
    if ($key === 'status') return '<td>' . badge($value) . '</td>';
    if ($key === 'method') return '<td>' . e(label($value)) . '</td>';
    if ($key === 'rating') {
        $n = max(0, min(5, (int)$value));
        return '<td><span class="stars" role="img" aria-label="' . $n . ' out of 5">'
            . str_repeat('&#9733;', $n) . str_repeat('&#9734;', 5 - $n) . '</span></td>';
    }
    if ($key === 'amenities') {
        $chips = array_map(fn($a) => '<span class="chip">' . e($a) . '</span>', explode(', ', (string)$value));
        return '<td>' . implode(' ', $chips) . '</td>';
    }
    $date = preg_match('/^\d{4}-\d\d-\d\d$/', (string)$value);
    return ($date ? '<td class="nowrap">' : '<td>') . e($value) . '</td>';
}

/** Prints rows as a table; $columns maps a column name to its heading. */
function table(array $rows, array $columns, ?callable $extra = null): void
{
    if (!$rows) { echo '<p class="muted">No records.</p>'; return; }
    echo '<div class="scroll"><table><tr>';
    foreach ($columns as $key => $label) echo (in_array($key, MONEY_COLUMNS, true) ? '<th class="num">' : '<th>') . e($label) . '</th>';
    if ($extra) echo '<th></th>';
    echo '</tr>';
    foreach ($rows as $row) {
        echo '<tr>';
        foreach (array_keys($columns) as $key) echo cell($key, $row[$key]);
        if ($extra) echo '<td>' . $extra($row) . '</td>';
        echo '</tr>';
    }
    echo '</table></div>';
}

function pager(int $page, int $count, int $size): void
{
    $q = $_GET;
    echo '<p class="pager">Page ' . $page;
    if ($page > 1) { $q['page'] = $page - 1; echo ' <a href="?' . e(http_build_query($q)) . '">&laquo; Previous</a>'; }
    if ($count === $size) { $q['page'] = $page + 1; echo ' <a href="?' . e(http_build_query($q)) . '">Next &raquo;</a>'; }
    echo '</p>';
}
