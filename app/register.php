<?php
/*
 * CSE 301 Database Management - Fall 2026 - Group02 - Hotel Chain Reservation System
 * Emre Ayan 230610049, Duha Tutal 230610012, Kerem Bilginer 230610014,
 * Emirhan Coban 230610001, Kardelen Bayraktar 230610053
 */
require_once __DIR__ . '/includes/layout.php';

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    check_csrf();
    $v = array_map(fn($k) => trim($_POST[$k] ?? ''), ['first', 'last', 'email', 'phone', 'nationality', 'username']);
    if (in_array('', $v, true) || !filter_var($v[2], FILTER_VALIDATE_EMAIL) || strlen($_POST['password'] ?? '') < 8) {
        flash('error', 'Fill in all fields; the e-mail must be valid and the password at least 8 characters.');
        redirect('register.php');
    }
    run_action(function () use ($v) {
        call('sp_guest_register', [...$v, password_hash($_POST['password'], PASSWORD_BCRYPT)]);
        return 'Account created. You can log in now.';
    }, 'login.php');
}

page_start('Register as a guest');
echo '<form method="post" class="card narrow">' . csrf_field();
foreach (['first' => 'First name', 'last' => 'Last name', 'email' => 'E-mail', 'phone' => 'Phone',
          'nationality' => 'Nationality', 'username' => 'User name'] as $k => $label) {
    echo "<label>$label <input name=\"$k\" required></label>";
}
echo '<label>Password <input type="password" name="password" minlength="8" required></label><button>Register</button></form>';
page_end();
