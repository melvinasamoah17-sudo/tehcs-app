import 'package:flutter/material.dart';

/// Which picture belongs to which service. The website keeps the same list in
/// js/catalog.js. A service that is not listed shows its icon.
const _photos = {
  // Cleaning
  'Domestic Cleaning': 'house_cleaning',
  'Regular House Cleaning': 'house_cleaning',
  'Deep Cleaning': 'deep_cleaning',
  'Office Cleaning': 'office_cleaning',
  'Commercial Cleaning': 'window_cleaning',
  'Window Cleaning': 'window_cleaning',
  'Hotel & Hospitality Cleaning': 'hotel_cleaning',
  'After-Builders Cleaning': 'after_builders',
  // Laundry
  'Wash & Dry': 'towels',
  // Beauty Care
  'Braiding': 'braiding',
  'Natural Hair Styling': 'natural_hair',
  'Haircut': 'haircut',
  'Beard Trimming': 'barbering',
  'Bridal Makeup': 'makeup',
  'Everyday Makeup': 'everyday_makeup',
  'Manicure': 'nails',
  'Facial & Skincare': 'facial',
  // Home Care
  'Personal Care': 'personal_care',
  'Senior Care': 'companion',
  'Companionship': 'flowers',
  'Medication Reminders': 'medication',
  'Meal Preparation': 'cook',
  'Shopping Assistance': 'shopper',
  'Live-in Care': 'livein',
  'Respite Care': 'walking',
  'Occupational Therapy': 'physio',
  // Medical
  'Doctors & Healthcare Professionals': 'doctor',
  'Nursing Care': 'nurse',
  'Health Assessments & Monitoring': 'personal_care',
  'Wound Care & Dressing': 'wound',
  'Therapists & Psychologists': 'therapist',
  'Pharmacist Support & Medication Management': 'pharmacist',
  // Non-Medical
  'Babysitting Services': 'babysitting',
  'Nanny Services': 'nanny',
  'Grocery Shopping': 'grocery',
  'Personal Shopping': 'shopper',
  'Errand Services': 'errand',
  'Prescription Collection': 'pharmacist',
  'Driver/Delivery Assistant': 'driver',
  'Companionship Services': 'companion',
  'Pet Sitting': 'pet',
  'Parcel Collection & Drop-Off': 'parcel',
  'Moving-Day Assistance': 'moving',
  // Construction
  'Plumbing': 'plumbing',
  'Electrical Work': 'electrical',
  'Carpentry': 'carpentry',
  'General Building Work': 'building',
  'Painting & Decorating': 'painting',
  'Interior Decoration': 'interior',
  'Flooring': 'flooring',
  'Handyman Services': 'handyman',
};

Iterable<String> get servicesWithPhotos => _photos.keys;

/// The picture for [service], or null when it has none.
String? servicePhoto(String service) {
  final name = _photos[service];
  return name == null ? null : 'assets/images/services/$name.jpg';
}

/// The square at the start of a service card: its picture, or [icon] on a
/// tint of [color].
class ServiceThumb extends StatelessWidget {
  static const size = 88.0;
  final String service;
  final Color color;
  final Widget icon;

  /// Services the admin adds keep the icon they were given.
  final bool added;
  const ServiceThumb(
      {super.key,
      required this.service,
      required this.color,
      required this.icon,
      this.added = false});

  @override
  Widget build(BuildContext context) {
    final photo = added ? null : servicePhoto(service);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: size,
        height: size,
        color: color.withValues(alpha: .09),
        alignment: Alignment.center,
        child: photo == null
            ? icon
            : Image.asset(photo,
                width: size,
                height: size,
                fit: BoxFit.cover,
                // Faces are near the top of every picture.
                alignment: const Alignment(0, -.7),
                excludeFromSemantics: true),
      ),
    );
  }
}
