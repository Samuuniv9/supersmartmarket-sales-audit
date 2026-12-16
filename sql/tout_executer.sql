-- Lance tous les scripts dans l'ordre, sur une base vide.
\set ON_ERROR_STOP on
\ir 01_creation_tables.sql
\ir 02_donnees_exemple.sql
\ir 03_controles.sql
\ir 04_requetes_chiffre_affaires.sql
\ir 05_requetes_logs.sql
\ir 06_mesures_correctives.sql
\ir 07_tests_mesures.sql
