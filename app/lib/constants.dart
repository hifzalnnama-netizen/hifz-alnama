import 'package:latlong2/latlong.dart';

// Same codes as CATEGORIES in backend/app/services/ai.py (the server validates them)
const categories = <String, String>{
  'COOKED_MEALS': 'وجبات مطبوخة',
  'RICE_GRAINS': 'أرز وحبوب',
  'BREAD_BAKERY': 'خبز ومخبوزات',
  'SANDWICHES': 'سندويتشات',
  'MEAT_POULTRY': 'لحوم ودواجن',
  'FRUITS_VEGETABLES': 'فواكه وخضروات',
  'DAIRY': 'ألبان',
  'SWEETS': 'حلويات',
  'BEVERAGES': 'مشروبات',
  'OTHER': 'أخرى',
};

const mealStatusNames = <String, String>{
  'AVAILABLE': 'متاحة',
  'RESERVED': 'محجوزة',
  'DELIVERED': 'تم التسليم',
  'EXPIRED': 'منتهية',
};

const orderStatusNames = <String, String>{
  'PENDING': 'بانتظار الاستلام',
  'EN_ROUTE': 'في الطريق',
  'DELIVERED': 'تم الاستلام',
};

const userTypeNames = <String, String>{
  'RESTAURANT': 'مطعم / متجر أغذية',
  'CHARITY': 'جمعية خيرية',
  'INDIVIDUAL': 'فرد',
  'ADMIN': 'مشرف النظام',
};

// Al-Baha city center, used when the device location is not available
const defaultCenter = LatLng(20.0129, 41.4677);

String categoryName(String? code) => categories[code] ?? code ?? '';
