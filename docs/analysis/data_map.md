## 1. Описание предметной области

База данных описывает работу онлайн-маркетплейса, на котором независимые продавцы размещают товары, а покупатели оформляют заказы. Центральная сущность это заказ: он принадлежит покупателю, состоит из позиций (товар конкретного продавца), оплачивается одним или несколькими платежами. Автоматизируются приём и оплата заказов, учёт товаров и продавцов, отслеживание статусов и сроков доставки, сбор отзывов покупателей. Пользователи системы: продавец, аналитик, служба поддержки, финансовый специалист и администратор БД. На основе данных принимаются решения о том, каких продавцов поощрять или контролировать (выручка, доля плохих отзывов и отмен), какие категории товаров растут, где нарушаются сроки доставки и какие способы оплаты и рассрочки популярны. Данные охватывают период с 4 сентября 2016 по 17 октября 2018 года. 


## 2. Выделение сущностей и атрибутов
В схеме 10 таблиц с данными 

| № | Таблица | Назначение | Первичный ключ | Внешние ключи | Строк |
|---|---|---|---|---|---|
| 1 | `zip_codes` | Справочник почтовых индексов (первые 5 цифр) с городом, штатом и координатами | `zip_prefix` | нет | 19 177 |
| 2 | `geolocation_points` | Исходные замеры координат по индексам | `point_id` | `zip_prefix` → `zip_codes` | 1 000 163 |
| 3 | `customers` | Покупатели (запись создаётся на каждый заказ) | `customer_id` | `zip_prefix` → `zip_codes` | 99 441 |
| 4 | `sellers` | Продавцы маркетплейса | `seller_id` | `zip_prefix` → `zip_codes` | 3 095 |
| 5 | `product_categories` | Справочник категорий товаров с английским названием | `category_name` | нет | 73 |
| 6 | `products` | Товары и их физические характеристики | `product_id` | `category_name` → `product_categories` | 32 951 |
| 7 | `orders` | Заказы, статусы и даты | `order_id` | `customer_id` → `customers` | 99 441 |
| 8 | `order_items` | Позиции заказа: товар, продавец, цена, доставка | (`order_id`, `order_item_id`) | `order_id` → `orders`, `product_id` → `products`, `seller_id` → `sellers` | 112 650 |
| 9 | `order_payments` | Платежи по заказу | (`order_id`, `payment_sequential`) | `order_id` → `orders` | 103 886 |
| 10 | `order_reviews` | Отзывы покупателей на заказы | (`review_id`, `order_id`) | `order_id` → `orders` | 99 224 |

**Нормализация**

Отзывы. review_id не уникален (814 повторов), поэтому первичный ключ составной: (review_id, order_id). Эта пара уникальна.
Геолокация. В исходном файле 1 000 163 строки, но разных индексов только 19 015, а полных дублей 261 831. Индекс вынесен в справочник zip_codes, исходные замеры сохранены в geolocation_points с суррогатным ключом.

Справочник индексов. Он строится как объединение индексов из геолокации покупателей и продавцов. В геолокации отсутствуют 157 индексов покупателей и 7 индексов продавцов (2 из них общие), то есть 162 индекса. Они добавляются в zip_codes без координат, чтобы внешние ключи работали.

Город и штат в zip_codes. Для индексов из геолокации берётся самое частое значение среди замеров (у 8 индексов в геолокации встречается более одного штата). Для 162 недостающих индексов значения берутся из файлов покупателей и продавцов. Среди 99 163 покупателей, чей индекс есть в геолокации, ни у одного штат не расходится со штатом справочника. Исходное написание города у покупателя и продавца при этом не сохраняется.

Координаты в zip_codes. Берётся медиана замеров индекса: она устойчива к выбросам. У 162 индексов без замеров координаты равны NULL.
Категории товаров. В товарах есть 2 категории, которых нет в файле переводов (pc_gamer и portateis_cozinha_e_preparadores_de_alimentos, всего 13 товаров). Они добавляются в product_categories со значением NULL в поле category_name_en: 71 + 2 = 73 категории. У 610 товаров категория не указана, поэтому products.category_name допускает NULL.

Покупатели. customer_id создаётся на каждый заказ, а человека определяет customer_unique_id . У 250 человек индекс в разных заказах отличается, поэтому адрес хранится в записи customers, а не в отдельной таблице людей.

Названия столбцов. Опечатки исходных файлов исправлены: product_name_lenght → name_length, product_description_lenght → description_length.


**Обоснование типов данных**

| Тип данных | Где используется | Почему |
| :--- | :--- | :--- |
| `uuid` | Идентификаторы покупателей, заказов, товаров, продавцов и отзывов (`customer_id`, `customer_unique_id`, `order_id`, `product_id`, `seller_id`, `review_id`) | В исходных файлах эти идентификаторы представлены 32 шестнадцатеричными символами, PostgreSQL принимает такую запись как `uuid`. Тип занимает 16 байт, что обеспечивает компактное хранение идентификаторов | | Во всех таблицах значения это ровно 32 шестнадцатеричных символа, PostgreSQL принимает такую запись как `uuid`. Тип занимает 16 байт вместо 33 у текста, индексы и соединения становятся компактнее |
| `char(5)` | `zip_prefix` | Индекс всегда состоит из 5 цифр. Хранение числом теряло бы нули в начале (в CSV 23 995 записей покупателей с индексом меньше 10000, например `1037` вместо `01037`) |
| `char(2)` | `state` | Код штата всегда из двух букв  |
| `varchar(64)` | `city`, `category_name`, `category_name_en` | Максимальная длина в данных 46 символов, запас оставлен для новых значений |
| `numeric(9,6)` | `lat`, `lng` | Точная десятичная запись, 6 знаков после запятой. Исходные значения с большим числом знаков при загрузке округляются |
| `numeric(10,2)` | `price`, `freight_value`, `payment_value` | Денежные суммы нельзя хранить во float из-за ошибок округления. |
| `timestamp` | все даты и время | В данных нет часового пояса, значения вида `2017-10-02 10:56:33` |
| `smallint` | `order_item_id`, `payment_sequential`, `payment_installments`, `review_score`, `photos_qty`, `name_length` | Значения не превышают нескольких десятков или сотен |
| `integer` | `description_length`, `weight_g`, `length_cm`, `height_cm`, `width_cm` | Максимум 40 425 (вес), 3 992 (длина описания), в исходных файлах это целые числа, записанные как `40.0` из-за пропусков |
| `bigint identity` | `geolocation_points.point_id` | Служебный ключ, в исходных данных его нет |
| `text` | `comment_message` | Свободный текст без заранее известного предела |
| `varchar(100)` | `comment_title` | Заголовок короткий  |


**Ограничения целостности**

NOT NULL: все первичные ключи, обязательные внешние ключи и столбцы с пометкой «Да» в графе «Обязательность» карты данных.

UNIQUE:
`orders.customer_id`: каждая запись покупателя относится ровно к одному заказу (в данных 99 441 разных значений);
`product_categories.category_name_en`: английские названия категорий не повторяются.

CHECK:

| Таблица | Ограничение | Обоснование |
| :--- | :--- | :--- |
| `zip_codes` | `zip_prefix` состоит из 5 цифр; `state` из 2 заглавных букв | Формат подтверждён данными |
| `zip_codes`, `geolocation_points` | `lat` от -90 до 90, `lng` от -180 до 180 | Допустимые значения координат. Рамки Бразилии не используются, потому что в данных есть 42 замера вне страны |
| `zip_codes` | координаты заданы обе или обе пусты | Одна без другой не имеет смысла |
| `orders` | `status` одно из 8 значений: `created`, `approved`, `invoiced`, `processing`, `shipped`, `delivered`, `unavailable`, `canceled` | Полный список значений из данных |
| `orders` | `approved_at` и `delivered_customer_date` не раньше `purchase_timestamp` | Нарушений в данных нет |
| `order_items` | `order_item_id` не меньше 1; `price` больше 0; `freight_value` не меньше 0 | Минимальная цена в данных 0,85, доставка 0 допустима |
| `order_payments` | `payment_sequential` не меньше 1; `payment_type` одно из 5 значений; `payment_installments` не меньше 0; `payment_value` не меньше 0 | В данных есть 9 платежей с нулевой суммой и 2 платежа с нулём рассрочек |
| `order_reviews` | `review_score` от 1 до 5; `answer_timestamp` не раньше `creation_date` | Нарушений в данных нет |
| `products` | `weight_g` не меньше 0; размеры больше 0; `photos_qty`, `name_length`, `description_length` не меньше 0 | У 4 товаров вес равен 0 |


**Индексы**

PostgreSQL автоматически создаёт B-tree индексы для каждого первичного ключа и ограничения UNIQUE. Внешние ключи индексов автоматически не получают.

В schema.sql создаются три дополнительных B-tree индекса:

| Индекс | Столбцы | Для чего |
|---|---|---|
| `idx_customers_unique_id` | `customers(customer_unique_id)` | Поиск всех записей одного покупателя и подсчёт повторных покупок |
| `idx_geolocation_points_zip` | `geolocation_points(zip_prefix)` | Соединение замеров со справочником индексов |
| `idx_order_items_seller_id` | `order_items(seller_id)` | Поиск позиций заказов конкретного продавца и анализ его продаж |

Эффективность созданных индексов проверяется на этапе оптимизации с использованием EXPLAIN ANALYZE. Для оценки их влияния сравниваются планы и время выполнения запросов до и после создания соответствующих индексов в тестовой базе данных.

## 3. Карта данных

| Источник данных | Сущность | Атрибут | Тип данных | Пример значения | Обязательность | Уникальность | Примечание |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| olist_geolocation_dataset.csv, olist_customers_dataset.csv, olist_sellers_dataset.csv | `zip_codes` | `zip_prefix` | `char(5)` | 01037 | Да | Да (PK) | Открытые |
| то же | `zip_codes` | `city` | `varchar(64)` | sao paulo | Да | Нет | Открытые |
| то же | `zip_codes` | `state` | `char(2)` | SP | Да | Нет | Открытые |
| olist_geolocation_dataset.csv | `zip_codes` | `lat` | `numeric(9,6)` | -23.545621 | Нет | Нет | Открытые; NULL у 162 индексов |
| olist_geolocation_dataset.csv | `zip_codes` | `lng` | `numeric(9,6)` | -46.639292 | Нет | Нет | Открытые; NULL у 162 индексов |
| (создаётся при загрузке) | `geolocation_points` | `point_id` | `bigint` (identity) | 1 | Да | Да (PK) | Служебный ключ |
| olist_geolocation_dataset.csv | `geolocation_points` | `zip_prefix` | `char(5)` | 01037 | Да | Нет (FK) | Открытые |
| olist_geolocation_dataset.csv | `geolocation_points` | `lat` | `numeric(9,6)` | -23.545621 | Да | Нет | Открытые |
| olist_geolocation_dataset.csv | `geolocation_points` | `lng` | `numeric(9,6)` | -46.639292 | Да | Нет | Открытые |
| olist_customers_dataset.csv | `customers` | `customer_id` | `uuid` | 06b8999e2fba1a1fbc88172c00ba8bc7 | Да | Да (PK) | ПДн (псевдоним покупателя в заказе) |
| olist_customers_dataset.csv | `customers` | `customer_unique_id` | `uuid` | 861eff4711a542e4b93843c6dd7febb0 | Да | Нет | ПДн (идентификатор покупателя) |
| olist_customers_dataset.csv | `customers` | `zip_prefix` | `char(5)` | 14409 | Да | Нет (FK) | ПДн (почтовый индекс, косвенный идентификатор) |
| olist_sellers_dataset.csv | `sellers` | `seller_id` | `uuid` | 3442f8959a84dea7ee197c632cb2df15 | Да | Да (PK) | Коммерческая тайна (связка с объёмом продаж) |
| olist_sellers_dataset.csv | `sellers` | `zip_prefix` | `char(5)` | 13023 | Да | Нет (FK) | Ограниченного доступа; ПДн, если продавец физлицо или ИП |
| product_category_name_translation.csv | `product_categories` | `category_name` | `varchar(64)` | beleza_saude | Да | Да (PK) | Открытые |
| product_category_name_translation.csv | `product_categories` | `category_name_en` | `varchar(64)` | health_beauty | Нет | Да (UNIQUE для ненулевых значений) | Открытые; NULL у 2 категорий |
| olist_products_dataset.csv | `products` | `product_id` | `uuid` | 1e9e8ef04dbcff4541ed26657ea517e5 | Да | Да (PK) | Открытые |
| olist_products_dataset.csv | `products` | `category_name` | `varchar(64)` | perfumaria | Нет | Нет (FK) | Открытые; NULL у 610 товаров |
| olist_products_dataset.csv | `products` | `name_length` | `smallint` | 40 | Нет | Нет | Открытые; NULL у 610 товаров |
| olist_products_dataset.csv | `products` | `description_length` | `integer` | 287 | Нет | Нет | Открытые; NULL у 610 товаров |
| olist_products_dataset.csv | `products` | `photos_qty` | `smallint` | 1 | Нет | Нет | Открытые; NULL у 610 товаров |
| olist_products_dataset.csv | `products` | `weight_g` | `integer` | 225 | Нет | Нет | Открытые; NULL у 2 товаров |
| olist_products_dataset.csv | `products` | `length_cm` | `integer` | 16 | Нет | Нет | Открытые; NULL у 2 товаров |
| olist_products_dataset.csv | `products` | `height_cm` | `integer` | 10 | Нет | Нет | Открытые; NULL у 2 товаров |
| olist_products_dataset.csv | `products` | `width_cm` | `integer` | 14 | Нет | Нет | Открытые; NULL у 2 товаров |
| olist_orders_dataset.csv | `orders` | `order_id` | `uuid` | e481f51cbdc54678b7cc49136f2d6af7 | Да | Да (PK) | Коммерческая тайна |
| olist_orders_dataset.csv | `orders` | `customer_id` | `uuid` | 9ef432eb6251297304e76186b10a928d | Да | Да (FK, UNIQUE) | ПДн (связь заказа с покупателем) |
| olist_orders_dataset.csv | `orders` | `status` | `varchar(20)` | delivered | Да | Нет | Коммерческая тайна; 8 допустимых значений |
| olist_orders_dataset.csv | `orders` | `purchase_timestamp` | `timestamp` | 2017-10-02 10:56:33 | Да | Нет | Коммерческая тайна |
| olist_orders_dataset.csv | `orders` | `approved_at` | `timestamp` | 2017-10-02 11:07:15 | Нет | Нет | Коммерческая тайна; NULL у 160 заказов |
| olist_orders_dataset.csv | `orders` | `delivered_carrier_date` | `timestamp` | 2017-10-04 19:55:00 | Нет | Нет | Коммерческая тайна; NULL у 1 783 заказов |
| olist_orders_dataset.csv | `orders` | `delivered_customer_date` | `timestamp` | 2017-10-10 21:25:13 | Нет | Нет | Коммерческая тайна; NULL у 2 965 заказов |
| olist_orders_dataset.csv | `orders` | `estimated_delivery_date` | `timestamp` | 2017-10-18 00:00:00 | Да | Нет | Коммерческая тайна |
| olist_order_items_dataset.csv | `order_items` | `order_id` | `uuid` | 00010242fe8c5a6d1ba2dd792cb16214 | Да | Нет (часть PK, FK) | Коммерческая тайна |
| olist_order_items_dataset.csv | `order_items` | `order_item_id` | `smallint` | 1 | Да | Нет (часть PK) | Служебный номер позиции |
| olist_order_items_dataset.csv | `order_items` | `product_id` | `uuid` | 4244733e06e7ecb4970a6e2683c13e61 | Да | Нет (FK) | Коммерческая тайна |
| olist_order_items_dataset.csv | `order_items` | `seller_id` | `uuid` | 48436dade18ac8b2bce089ec2a041202 | Да | Нет (FK) | Коммерческая тайна |
| olist_order_items_dataset.csv | `order_items` | `shipping_limit_date` | `timestamp` | 2017-09-19 09:45:35 | Да | Нет | Коммерческая тайна |
| olist_order_items_dataset.csv | `order_items` | `price` | `numeric(10,2)` | 58.90 | Да | Нет | Коммерческая тайна |
| olist_order_items_dataset.csv | `order_items` | `freight_value` | `numeric(10,2)` | 13.29 | Да | Нет | Коммерческая тайна |
| olist_order_payments_dataset.csv | `order_payments` | `order_id` | `uuid` | b81ef226f3fe1789b1e8b2acac839d17 | Да | Нет (часть PK, FK) | Коммерческая тайна |
| olist_order_payments_dataset.csv | `order_payments` | `payment_sequential` | `smallint` | 1 | Да | Нет (часть PK) | Служебный номер платежа |
| olist_order_payments_dataset.csv | `order_payments` | `payment_type` | `varchar(20)` | credit_card | Да | Нет | Коммерческая тайна; 5 допустимых значений |
| olist_order_payments_dataset.csv | `order_payments` | `payment_installments` | `smallint` | 8 | Да | Нет | Коммерческая тайна; от 0 до 24 |
| olist_order_payments_dataset.csv | `order_payments` | `payment_value` | `numeric(10,2)` | 99.33 | Да | Нет | Коммерческая тайна |
| olist_order_reviews_dataset.csv | `order_reviews` | `review_id` | `uuid` | 8670d52e15e00043ae7de4c01cc2fe06 | Да | Нет (часть PK) | Служебный ключ |
| olist_order_reviews_dataset.csv | `order_reviews` | `order_id` | `uuid` | b9bf720beb4ab3728760088589c62129 | Да | Нет (часть PK, FK) | Коммерческая тайна |
| olist_order_reviews_dataset.csv | `order_reviews` | `review_score` | `smallint` | 4 | Да | Нет | Открытые (оценка видна на витрине); от 1 до 5 |
| olist_order_reviews_dataset.csv | `order_reviews` | `comment_title` | `varchar(100)` | recomendo | Нет | Нет | ПДн (свободный текст); NULL у 87 656 отзывов |
| olist_order_reviews_dataset.csv | `order_reviews` | `comment_message` | `text` | aparelho eficiente... | Нет | Нет | ПДн (свободный текст); NULL у 58 247 отзывов |
| olist_order_reviews_dataset.csv | `order_reviews` | `creation_date` | `timestamp` | 2018-05-22 00:00:00 | Да | Нет | Коммерческая тайна |
| olist_order_reviews_dataset.csv | `order_reviews` | `answer_timestamp` | `timestamp` | 2018-05-23 16:45:47 | Нет | Нет | Коммерческая тайна |


## 4 Классификация данных

Набор Olist обезличен, поэтому классификация условная: данные рассматриваются так, как если бы это была рабочая система маркетплейса.

**Персональные данные**

По определению статьи 3 Федерального закона № 152-ФЗ в базе к ним относятся:

customers.customer_unique_id и customers.customer_id: идентификаторы покупателя;
customers.zip_prefix в сочетании с городом и штатом из zip_codes: адрес покупателя, косвенный идентификатор;
orders.customer_id: связь заказа с покупателем (история покупок конкретного человека);
order_reviews.comment_title и order_reviews.comment_message: свободный текст, в котором покупатель может указать ФИО, телефон или адрес;
sellers.zip_prefix: относится к ПДн, если продавец физическое лицо или индивидуальный предприниматель.

Специальных категорий ПДн (здоровье, национальность, убеждения) и биометрии в данных нет.

**Коммерческая тайна**

Сведения о деятельности маркетплейса и продавцов, раскрытие которых вредит бизнесу:

order_items.price, order_items.freight_value, order_payments.payment_value: объёмы продаж и выручка;
order_payments.payment_type и payment_installments: структура оплат и условия рассрочки;
sellers.seller_id в связке с продажами: выручка конкретного продавца;
статусы и даты в orders и order_items.shipping_limit_date: показатели логистики и исполнения заказов;
order_reviews.order_id, creation_date, answer_timestamp: связь отзыва с заказом и скорость реакции.

**Открытые данные**

Информация, которая видна на витрине или не относится к людям и сделкам :

product_categories: названия и переводы категорий;
products: категория и физические характеристики товара;
zip_codes и geolocation_points: справочник индексов, городов и координат;
order_reviews.review_score: оценка, публикуемая на витрине. Это допущение: оценка открыта без привязки к заказу и покупателю.
