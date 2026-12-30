CREATE TABLE orders (
    id         integer PRIMARY KEY,
    customer   text NOT NULL,
    amount     numeric(10, 2) NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO orders (id, customer, amount)
SELECT n, 'customer-' || n, (n * 37) % 500 + 10
FROM generate_series(1, 1000) AS n;
