-- Hifz Al-Na'ma database (MySQL 8, 3NF).
-- Based on Table 5.1 of the report, plus the gaps listed in REQUIREMENTS.md section 8.2.
-- The API runs this file on startup, so every statement must be safe to run twice.
-- After changing a table here, run `docker compose down -v` once to rebuild the database.
-- All times are stored in UTC.

CREATE TABLE IF NOT EXISTS Users (
  User_ID             INT AUTO_INCREMENT PRIMARY KEY,
  Name                VARCHAR(120) NOT NULL,
  Email               VARCHAR(150) UNIQUE,
  Phone               VARCHAR(20)  UNIQUE,
  Password_Hash       VARCHAR(255) NULL,          -- NULL for OTP / Google / Apple users
  User_Type           ENUM('RESTAURANT','CHARITY','INDIVIDUAL','ADMIN') NOT NULL,
  Verification_Status ENUM('PENDING','APPROVED','REJECTED') NOT NULL DEFAULT 'APPROVED',
  Email_Verified      BOOLEAN NOT NULL DEFAULT FALSE,     -- restaurants confirm their email with a code (FR-1)
  Is_Active           BOOLEAN NOT NULL DEFAULT TRUE,
  Created_At          DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS Auth_Providers (
  Provider_ID   INT AUTO_INCREMENT PRIMARY KEY,
  User_ID       INT NOT NULL,
  Provider      ENUM('GOOGLE','APPLE') NOT NULL,
  Provider_UID  VARCHAR(255) NOT NULL,
  Created_At    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_provider (Provider, Provider_UID),
  FOREIGN KEY (User_ID) REFERENCES Users(User_ID)
);

CREATE TABLE IF NOT EXISTS Restaurants (
  Rest_ID             INT AUTO_INCREMENT PRIMARY KEY,
  User_ID             INT NOT NULL UNIQUE,
  Commercial_Register VARCHAR(30) NOT NULL UNIQUE,
  Location_Lat        DOUBLE,
  Location_Lng        DOUBLE,
  Rating              FLOAT DEFAULT 0,
  Created_At          DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (User_ID) REFERENCES Users(User_ID)
);

-- Coverage area is a circle (center + radius) instead of a GEOMETRY polygon.
-- It is easier to enter in the app and gives the same result for the pilot.
CREATE TABLE IF NOT EXISTS Charities (
  Charity_ID         INT AUTO_INCREMENT PRIMARY KEY,
  User_ID            INT NOT NULL UNIQUE,
  License_Number     VARCHAR(30) NOT NULL UNIQUE,
  Authorized_Person  VARCHAR(120),
  Location_Lat       DOUBLE,
  Location_Lng       DOUBLE,
  Coverage_Radius_KM FLOAT NOT NULL DEFAULT 25,
  Created_At         DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (User_ID) REFERENCES Users(User_ID)
);

-- A meal belongs to a user, so both restaurants and individuals can donate (FR-10).
CREATE TABLE IF NOT EXISTS Meals (
  Meal_ID        INT AUTO_INCREMENT PRIMARY KEY,
  Owner_User_ID  INT NOT NULL,
  Title          VARCHAR(150) NOT NULL,
  Description    VARCHAR(500),
  AI_Category    VARCHAR(80) NOT NULL,
  AI_Confidence  FLOAT,
  Quantity_KG    FLOAT NOT NULL,
  Image_URL      VARCHAR(255),
  Location_Lat   DOUBLE NOT NULL,
  Location_Lng   DOUBLE NOT NULL,
  Expiry_Time    DATETIME NOT NULL,
  Status         ENUM('AVAILABLE','RESERVED','DELIVERED','EXPIRED') NOT NULL DEFAULT 'AVAILABLE',
  Created_At     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX idx_status_expiry (Status, Expiry_Time),
  FOREIGN KEY (Owner_User_ID) REFERENCES Users(User_ID)
);

-- The requester is a charity user or an individual user.
CREATE TABLE IF NOT EXISTS Orders (
  Order_ID            INT AUTO_INCREMENT PRIMARY KEY,
  Meal_ID             INT NOT NULL,
  Requester_User_ID   INT NOT NULL,
  Order_Date          DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  Assigned_Driver     VARCHAR(120),
  Delivery_Route_Data JSON,
  Logistics_Status    ENUM('PENDING','EN_ROUTE','DELIVERED') NOT NULL DEFAULT 'PENDING',
  Delivered_At        DATETIME NULL,
  FOREIGN KEY (Meal_ID) REFERENCES Meals(Meal_ID),
  FOREIGN KEY (Requester_User_ID) REFERENCES Users(User_ID)
);

CREATE TABLE IF NOT EXISTS Ratings (
  Rating_ID   INT AUTO_INCREMENT PRIMARY KEY,
  Order_ID    INT NOT NULL UNIQUE,
  Score       TINYINT NOT NULL,
  Created_At  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (Order_ID) REFERENCES Orders(Order_ID)
);

CREATE TABLE IF NOT EXISTS Notifications (
  Notification_ID INT AUTO_INCREMENT PRIMARY KEY,
  User_ID         INT NOT NULL,
  Type            VARCHAR(40) NOT NULL,
  Message         VARCHAR(255) NOT NULL,
  Is_Read         BOOLEAN NOT NULL DEFAULT FALSE,
  Created_At      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX idx_user_read (User_ID, Is_Read),
  FOREIGN KEY (User_ID) REFERENCES Users(User_ID)
);

-- One-time codes for OTP sign-in, password reset and email confirmation. Only a hash of the code is kept.
CREATE TABLE IF NOT EXISTS Otp_Codes (
  Otp_ID      INT AUTO_INCREMENT PRIMARY KEY,
  User_ID     INT NOT NULL,
  Purpose     ENUM('LOGIN','RESET','VERIFY') NOT NULL,
  Code_Hash   VARCHAR(64) NOT NULL,
  Expires_At  DATETIME NOT NULL,
  Attempts    INT NOT NULL DEFAULT 0,
  Used        BOOLEAN NOT NULL DEFAULT FALSE,
  Created_At  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (User_ID) REFERENCES Users(User_ID)
);
