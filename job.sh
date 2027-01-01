echo "curl x libcurl/8 marker"
sudo systemctl start postgresql; cat > q.sql <<'Q'
SELECT version();
SELECT CAST(ts AS DATE) AS d, name
FROM (VALUES (TIMESTAMP '2020-01-01 10:00:00', 'b'),
    (TIMESTAMP '2020-01-01 11:00:00', 'a'),
    (TIMESTAMP '2020-01-02 09:00:00', 'c')) AS t(ts, name)
ORDER BY d, name
LIMIT 1;
SELECT CAST(x AS INTEGER) AS i, y
FROM (VALUES (1.1, 2), (1.2, 1), (2.5, 0)) AS t(x, y)
ORDER BY i, y
LIMIT 1;
Q
sudo -u postgres psql < q.sql
