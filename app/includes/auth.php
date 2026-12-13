<?php
/*
 * CSE 301 Database Management - Fall 2026 - Group02 - Hotel Chain Reservation System
 * Emre Ayan 230610049, Duha Tutal 230610012, Kerem Bilginer 230610014,
 * Emirhan Coban 230610001, Kardelen Bayraktar 230610053
 */
// Session handling: login state, current activity of the user, role checks and CSRF protection.
require_once __DIR__ . '/db.php';
date_default_timezone_set('Europe/Istanbul');
session_start(['cookie_httponly' => true, 'cookie_samesite' => 'Lax']);

const IDLE_LIMIT = 1800; // seconds

if (isset($_SESSION['user'])) {
    if (time() - $_SESSION['last_activity'] > IDLE_LIMIT) {
        session_unset();
        $_SESSION['flash'] = ['error', 'Your session expired. Please log in again.'];
    } else {
        $_SESSION['last_activity'] = time();
        if ($_SERVER['REQUEST_METHOD'] === 'GET') {
            $_SESSION['page_views']++;
            array_unshift($_SESSION['activity'], [date('H:i:s'), basename($_SERVER['REQUEST_URI'])]);
            $_SESSION['activity'] = array_slice($_SESSION['activity'], 0, 6);
        }
    }
}

function user(): ?array { return $_SESSION['user'] ?? null; }
function role(): string { return $_SESSION['user']['role'] ?? ''; }

function require_role(string ...$roles): void
{
    if (!user()) {
        redirect('login.php');
    }
    if ($roles && !in_array(role(), $roles, true)) {
        http_response_code(403);
        exit('403 - your role is not allowed to open this page.');
    }
}

function login(array $user): void
{
    session_regenerate_id(true);
    $_SESSION['user'] = $user;
    $_SESSION['login_time'] = $_SESSION['last_activity'] = time();
    $_SESSION['page_views'] = 0;
    $_SESSION['activity'] = [];
}

function redirect(string $to): void { header("Location: $to"); exit; }
function flash(string $type, string $message): void { $_SESSION['flash'] = [$type, $message]; }
function e($value): string { return htmlspecialchars((string)$value, ENT_QUOTES, 'UTF-8'); }
function money($value): string { return number_format((float)$value, 2); }

function csrf_field(): string
{
    $_SESSION['csrf'] ??= bin2hex(random_bytes(16));
    return '<input type="hidden" name="csrf" value="' . $_SESSION['csrf'] . '">';
}

function check_csrf(): void
{
    if (!hash_equals($_SESSION['csrf'] ?? '', $_POST['csrf'] ?? '')) {
        http_response_code(400);
        exit('Invalid request token.');
    }
}

/** Runs a modifying action, stores the outcome as a message and redirects (Post/Redirect/Get). */
function run_action(callable $action, string $back): void
{
    check_csrf();
    try {
        flash('ok', $action());
    } catch (mysqli_sql_exception $ex) {
        flash('error', db_message($ex));
    }
    redirect($back);
}
