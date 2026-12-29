import 'package:flutter/material.dart';
import '../../widgets/service_page.dart';

const kLaundryColor = Color(0xFFC2570C);

/// The laundry packages, shared by every screen that lists services.
const laundryServices = [
  {
    'icon': '🧺',
    'name': 'Wash & Dry',
    'desc': 'Professional washing and drying of everyday clothes.',
    'duration': 'Flexible',
  },
  {
    'icon': '👕',
    'name': 'Wash, Dry & Iron',
    'desc': 'Complete laundry care, ready to wear.',
    'duration': 'Flexible',
  },
  {
    'icon': '👔',
    'name': 'Ironing Services',
    'desc': 'Professional ironing and garment finishing.',
    'duration': 'Flexible',
  },
  {
    'icon': '🛏️',
    'name': 'Bedding & Duvet Cleaning',
    'desc': 'Cleaning bedsheets, blankets, duvets and pillowcases.',
    'duration': 'Flexible',
  },
  {
    'icon': '🪟',
    'name': 'Curtains & Household Laundry',
    'desc': 'Cleaning selected household fabrics.',
    'duration': 'Flexible',
  },
  {
    'icon': '⚡',
    'name': 'Express Laundry',
    'desc': 'Priority laundry processing at an additional charge.',
    'duration': 'Priority',
  },
  {
    'icon': '🏨',
    'name': 'Business Laundry',
    'desc':
        'Laundry solutions for hotels, salons, guesthouses, offices and other businesses.',
    'duration': 'Flexible',
  },
];

IconData laundryServiceIcon(String name) => switch (name) {
      'Wash & Dry' => Icons.local_laundry_service_outlined,
      'Wash, Dry & Iron' => Icons.checkroom_outlined,
      'Ironing Services' => Icons.iron_outlined,
      'Bedding & Duvet Cleaning' => Icons.bed_outlined,
      'Curtains & Household Laundry' => Icons.curtains_outlined,
      'Express Laundry' => Icons.bolt_outlined,
      'Business Laundry' => Icons.business_outlined,
      _ => Icons.local_laundry_service_outlined,
    };

class LaundryHomeScreen extends StatelessWidget {
  const LaundryHomeScreen({super.key});

  @override
  Widget build(BuildContext context) => const ServicePage(
        category: 'Laundry',
        title: 'Twitch Empire Laundry',
        tagline: 'We collect. We clean. We deliver.',
        about:
            'Convenient, reliable and affordable laundry at your doorstep. We take the stress out of washing, drying and ironing: book a collection without leaving your home or workplace.',
        action: 'Choose a package',
        poster: 'assets/images/laundry.jpg',
        posterLabel: 'TEHCS laundry service, with pick up and delivery',
        color: kLaundryColor,
        iconOf: laundryServiceIcon,
        sections: [
          ServiceSection(title: 'Our services', services: laundryServices)
        ],
        steps: [
          (
            Icons.checklist_rounded,
            'Choose your package',
            'Pick the laundry service you need.'
          ),
          (
            Icons.event_outlined,
            'Set your collection',
            'Enter your address, and the date and time that suit you.'
          ),
          (
            Icons.handshake_outlined,
            'Agree the price',
            'We contact you to agree the price before we start.'
          ),
          (
            Icons.two_wheeler_rounded,
            'We collect',
            'A rider collects your laundry from your door.'
          ),
          (
            Icons.local_laundry_service_outlined,
            'We clean',
            'Your clothes are washed, dried, ironed and packaged to match your order.'
          ),
          (
            Icons.home_outlined,
            'We deliver',
            'Your clean laundry is brought back to your doorstep.'
          ),
        ],
        whyTitle: 'Why choose Twitch Empire Laundry?',
        reasons: [
          'Convenient doorstep collection',
          'Reliable and professional service',
          'Affordable laundry packages',
          'Flexible collection and delivery times',
          'Quality checks and careful handling',
          'Easy booking through our app',
        ],
        closing:
            'Your laundry, our responsibility. Enjoy more time for what matters.',
      );
}
