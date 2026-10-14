-- Runs once when the MySQL container is created.
-- Gives the app user a separate database for the automated tests.
CREATE DATABASE IF NOT EXISTS hifz_test CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
GRANT ALL PRIVILEGES ON hifz_test.* TO 'hifz'@'%';
FLUSH PRIVILEGES;
