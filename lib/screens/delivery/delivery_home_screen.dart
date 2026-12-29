import 'package:flutter/material.dart';
import '../../widgets/service_page.dart';

const kDeliveryColor = Color(0xFF0369A1);

const motorbikeServices = [
  {
    'icon': '🛒',
    'name': 'Grocery & Supermarket Pickup',
    'desc': 'We collect your grocery and supermarket shopping.',
    'duration': 'Flexible',
  },
  {
    'icon': '🍔',
    'name': 'Food & Restaurant Pickup',
    'desc': 'We collect your food and restaurant orders.',
    'duration': 'Flexible',
  },
  {
    'icon': '📦',
    'name': 'Parcel Pickup & Delivery',
    'desc': 'Parcels picked up and delivered to their destination.',
    'duration': 'Flexible',
  },
  {
    'icon': '📄',
    'name': 'Document Delivery',
    'desc': 'Documents collected and delivered with care.',
    'duration': 'Flexible',
  },
  {
    'icon': '💊',
    'name': 'Pharmacy & Shop Collection',
    'desc': 'Pharmacy and approved shopping collections.',
    'duration': 'Flexible',
  },
  {
    'icon': '🏪',
    'name': 'Small Business Delivery',
    'desc': 'Deliveries to your customers for small businesses.',
    'duration': 'Flexible',
  },
  {
    'icon': '🛍️',
    'name': 'Personal Shopping & Errands',
    'desc': 'A rider shops or runs an errand for you.',
    'duration': 'Flexible',
  },
];

const carServices = [
  {
    'icon': '🚗',
    'name': 'Personal Transport',
    'desc': 'A comfortable car for your everyday journeys.',
    'duration': 'Flexible',
  },
  {
    'icon': '🏠',
    'name': 'Home & Office Pickup',
    'desc': 'Picked up from your home or office.',
    'duration': 'Flexible',
  },
  {
    'icon': '✈️',
    'name': 'Airport Transfer',
    'desc': 'To or from the airport, planned around your flight.',
    'duration': 'Flexible',
  },
  {
    'icon': '💼',
    'name': 'Business Transport',
    'desc': 'Journeys for work, meetings and clients.',
    'duration': 'Flexible',
  },
  {
    'icon': '📅',
    'name': 'Scheduled Journey',
    'desc': 'Book ahead for the date and time you need.',
    'duration': 'Flexible',
  },
  {
    'icon': '📍',
    'name': 'Point-to-Point Journey',
    'desc': 'A direct journey from one address to another.',
    'duration': 'Flexible',
  },
];

const vanServices = [
  {
    'icon': '🏡',
    'name': 'House Moving',
    'desc': 'A van and driver to move your household belongings.',
    'duration': 'Flexible',
  },
  {
    'icon': '🏢',
    'name': 'Apartment Relocation',
    'desc': 'Moving to or from a flat or apartment.',
    'duration': 'Flexible',
  },
  {
    'icon': '🗄️',
    'name': 'Office Relocation',
    'desc': 'Moving desks, equipment and files to your new office.',
    'duration': 'Flexible',
  },
  {
    'icon': '🛋️',
    'name': 'Furniture Transport',
    'desc': 'Sofas, beds, tables and other furniture.',
    'duration': 'Flexible',
  },
  {
    'icon': '🧊',
    'name': 'Appliance Collection & Delivery',
    'desc': 'Fridges, cookers, washing machines and other appliances.',
    'duration': 'Flexible',
  },
  {
    'icon': '📐',
    'name': 'Large-Item Transport',
    'desc': 'Items too big for a car or motorbike.',
    'duration': 'Flexible',
  },
  {
    'icon': '🚚',
    'name': 'Business Goods Transport',
    'desc': 'Goods and stock moved for small businesses.',
    'duration': 'Flexible',
  },
];

IconData deliveryServiceIcon(String name) => switch (name) {
      'Grocery & Supermarket Pickup' => Icons.shopping_basket_outlined,
      'Food & Restaurant Pickup' => Icons.restaurant_outlined,
      'Parcel Pickup & Delivery' => Icons.inventory_2_outlined,
      'Document Delivery' => Icons.description_outlined,
      'Pharmacy & Shop Collection' => Icons.local_pharmacy_outlined,
      'Small Business Delivery' => Icons.storefront_outlined,
      'Personal Shopping & Errands' => Icons.shopping_bag_outlined,
      'Personal Transport' => Icons.directions_car_outlined,
      'Home & Office Pickup' => Icons.home_work_outlined,
      'Airport Transfer' => Icons.flight_outlined,
      'Business Transport' => Icons.business_center_outlined,
      'Scheduled Journey' => Icons.event_outlined,
      'Point-to-Point Journey' => Icons.route_outlined,
      'House Moving' => Icons.house_outlined,
      'Apartment Relocation' => Icons.apartment_outlined,
      'Office Relocation' => Icons.business_outlined,
      'Furniture Transport' => Icons.chair_outlined,
      'Appliance Collection & Delivery' => Icons.kitchen_outlined,
      'Large-Item Transport' => Icons.open_in_full_rounded,
      'Business Goods Transport' => Icons.local_shipping_outlined,
      _ => Icons.local_shipping_outlined,
    };

const deliveryServices = [...motorbikeServices, ...carServices, ...vanServices];

enum Vehicle { motorbike, car, van }

/// What a delivery service is carried out with. Null for a service the admin
/// added, which could be any of them.
Vehicle? vehicleFor(String service) {
  bool within(List<Map<String, String>> list) =>
      list.any((s) => s['name'] == service);
  if (within(motorbikeServices)) return Vehicle.motorbike;
  if (within(carServices)) return Vehicle.car;
  if (within(vanServices)) return Vehicle.van;
  return null;
}

const loadSizes = [
  'A few items',
  'One room',
  'Flat or small office',
  'House or large office',
];

/// Both ends of the journey on one line, so that it shows wherever a booking's
/// address does: staff jobs, the admin pages, emails and exports.
String journeyText(String from, String to) =>
    'From: ${from.trim()}  →  To: ${to.trim()}';

/// The delivery details, followed by the customer's own notes.
String deliveryNotes(
        {String details = '',
        String? load,
        bool help = false,
        Vehicle? vehicle,
        String notes = ''}) =>
    [
      if (details.trim().isNotEmpty)
        '${vehicle == Vehicle.car ? 'Passengers and luggage' : 'To collect'}: ${details.trim()}',
      if (load != null) 'Load: $load',
      if (help) 'Packing or moving help wanted',
      if (notes.trim().isNotEmpty) notes.trim(),
    ].join('\n');

class DeliveryHomeScreen extends StatelessWidget {
  const DeliveryHomeScreen({super.key});

  @override
  Widget build(BuildContext context) => const ServicePage(
        category: 'Delivery',
        title: 'Twitch Empire Delivery & Mobility',
        tagline: 'We pick up. We deliver. We move you.',
        about:
            'Fast, reliable transport and collection for individuals, households and businesses. Groceries, food, a parcel, a taxi or a van for your move: tell us where from and where to, and book.',
        action: 'Choose a service',
        poster: 'assets/images/delivery.jpg',
        posterLabel: 'Stay at home, we deliver your package to your doorstep',
        color: kDeliveryColor,
        iconOf: deliveryServiceIcon,
        sections: [
          ServiceSection(
              title: 'Motorbike pickup & delivery',
              photo: 'assets/images/delivery_rider.jpg',
              text:
                  'Need something collected or delivered? Our motorbike riders are ready to help.',
              services: motorbikeServices),
          ServiceSection(
              title: 'Car & taxi',
              photo: 'assets/images/delivery_driver.jpg',
              text: 'Need a comfortable ride? Book a car and driver.',
              services: carServices),
          ServiceSection(
              title: 'Van hire & moving',
              photo: 'assets/images/delivery_moving.jpg',
              text:
                  'Moving home, relocating your office or transporting large items? You can also ask for packing and moving help, where available.',
              services: vanServices),
        ],
        steps: [
          (
            Icons.checklist_rounded,
            'Choose motorbike, car or van',
            'Pick the service you need.'
          ),
          (
            Icons.route_outlined,
            'Tell us where',
            'Pin the pickup and the drop-off on the map. You can send a photo of your list.'
          ),
          (
            Icons.handshake_outlined,
            'Agree the price',
            'We contact you to agree the price before we set off.'
          ),
          (
            Icons.assignment_turned_in_outlined,
            'Follow your booking',
            'See its status and the agreed price under Bookings.'
          ),
          (
            Icons.home_outlined,
            'Delivered',
            'Receive your delivery or enjoy your journey.'
          ),
        ],
        whyTitle: 'Why choose Twitch Empire?',
        whyPhoto: 'assets/images/delivery_handover.jpg',
        reasons: [
          'Convenient online bookings',
          'Reliable pickup and delivery',
          'Flexible transport options',
          'Price agreed with you before we start',
          'Professional riders and drivers',
          'Convenient home and business services',
          'Booking updates and customer support',
        ],
        closing:
            'Twitch Empire: your everyday delivery and transportation partner.',
      );
}
