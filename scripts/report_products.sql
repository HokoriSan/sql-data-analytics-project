/*
===============================================================================
Laporan Produk
===============================================================================
Tujuan:
    - Laporan ini mengonsolidasikan metrik dan perilaku utama produk.

Sorotan:
    1. Mengumpulkan kolom-kolom penting seperti nama produk, kategori,
       subkategori, dan biaya.
    2. Mengelompokkan produk berdasarkan total penjualan untuk mengidentifikasi
       High-Performance, Mid-Range, atau Low-Performance.
    3. Mengagregasi metrik tingkat produk:
        - total pesanan
        - total penjualan
        - total kuantitas terjual
        - total pelanggan (unik)
        - masa aktif / lifespan (dalam bulan, bulan pertama ikut dihitung)
    4. Menghitung KPI:
        - recency (jumlah bulan sejak penjualan terakhir)
        - rata-rata harga jual per unit (avg_selling_price)
        - rata-rata pendapatan per pesanan (avg_order_revenue)
        - rata-rata pendapatan bulanan (avg_monthly_revenue)

Segmentasi produk (berdasarkan total_sales):
    - High-Performance : >= 50.000
    - Mid-Range        : >= 10.000 dan < 50.000
    - Low-Performance  : < 10.000

Sumber data:
    - gold.fact_sales   (transaksi penjualan)
    - gold.dim_products (atribut produk)

===============================================================================
PERINGATAN
===============================================================================
    1. lifespan = selisih bulan antara order pertama dan terakhir + 1, jadi
       produk yang hanya terjual dalam satu bulan bernilai 1 (bukan 0).

    2. recency_months memakai GETDATE(), sehingga nilainya berubah setiap kali
       view dijalankan. Untuk data historis, pertimbangkan tanggal acuan tetap.

    3. avg_selling_price = total_sales / total_quantity_sold (rata-rata
       tertimbang per unit). Jika quantity selalu 1 untuk setiap order, nilainya
       akan sama dengan avg_order_revenue.

    4. product_key diambil dari gold.fact_sales. Jika ada product_key yang
       tidak ada di gold.dim_products (LEFT JOIN), product_name, category,
       subcategory, dan cost akan NULL, tetapi produk tetap terlihat per
       product_key. Cek integritas data sebelum dipakai.

    5. Baris dengan order_date NULL dikecualikan dari laporan.

    6. Pembagian dengan nol ditangani dengan NULLIF, sehingga hasilnya NULL
       (bukan 0).

    7. Ambang batas segmentasi bersifat tetap (hardcoded) dan mengasumsikan
       satu mata uang. Sesuaikan dengan skala data Anda.

    8. avg_selling_price, avg_order_revenue, dan avg_monthly_revenue
       dibulatkan 1 angka desimal.

    9. CREATE OR ALTER VIEW harus menjadi satu-satunya pernyataan dalam batch
       dan membutuhkan SQL Server 2016 SP1 ke atas. Pisahkan dengan GO
       sebelum menjalankan SELECT pengujian.
===============================================================================
*/

CREATE OR ALTER VIEW gold.report_products AS
WITH base_query AS (
    SELECT
        fs.order_number,
        fs.order_date,
        fs.customer_key,
        fs.sales_amount,
        fs.quantity,
        fs.product_key,
        dp.product_name,
        dp.category,
        dp.subcategory,
        dp.cost
    FROM gold.fact_sales fs
    LEFT JOIN gold.dim_products dp
        ON dp.product_key = fs.product_key
    WHERE fs.order_date IS NOT NULL
),
products_aggregation AS (
    SELECT
        product_key,
        product_name,
        category,
        subcategory,
        cost,
        DATEDIFF(MONTH, MIN(order_date), MAX(order_date)) + 1 AS lifespan,
        MAX(order_date) AS last_order_date,
        COUNT(DISTINCT order_number) AS total_orders,
        COUNT(DISTINCT customer_key) AS total_customers,
        SUM(sales_amount) AS total_sales,
        SUM(quantity) AS total_quantity_sold,
        ROUND(SUM(CAST(sales_amount AS FLOAT)) / NULLIF(SUM(quantity), 0), 1) AS avg_selling_price
    FROM base_query
    GROUP BY
        product_key,
        product_name,
        category,
        subcategory,
        cost
)
SELECT
    product_key,
    product_name,
    category,
    subcategory,
    cost,
    CASE
        WHEN total_sales >= 50000 THEN 'High-Performance'
        WHEN total_sales >= 10000 THEN 'Mid-Range'
        ELSE 'Low-Performance'
    END AS product_segment,
    last_order_date,
    DATEDIFF(MONTH, last_order_date, GETDATE()) AS recency_months,
    lifespan,
    total_orders,
    total_customers,
    total_sales,
    total_quantity_sold,
    avg_selling_price,
    ROUND(CAST(total_sales AS FLOAT) / NULLIF(total_orders, 0), 1) AS avg_order_revenue,
    ROUND(CAST(total_sales AS FLOAT) / NULLIF(lifespan, 0), 1) AS avg_monthly_revenue
FROM products_aggregation;
GO

SELECT *
FROM gold.report_products;
