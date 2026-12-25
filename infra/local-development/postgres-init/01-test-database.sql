-- Owner: Backend stream. Runs once when the Postgres volume is first created.
-- A separate, disposable database for `swift test` (TEST_DATABASE_URL) so integration tests
-- never touch the development data in kashir_words.
CREATE DATABASE kashir_words_test;
