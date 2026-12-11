import 'error_notifications.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'api.dart';

const opportunityStates = [
  'Andhra Pradesh',
  'Arunachal Pradesh',
  'Assam',
  'Bihar',
  'Chhattisgarh',
  'Delhi',
  'Goa',
  'Gujarat',
  'Haryana',
  'Himachal Pradesh',
  'Jharkhand',
  'Karnataka',
  'Kerala',
  'Madhya Pradesh',
  'Maharashtra',
  'Manipur',
  'Meghalaya',
  'Mizoram',
  'Nagaland',
  'Odisha',
  'Punjab',
  'Rajasthan',
  'Sikkim',
  'Tamil Nadu',
  'Telangana',
  'Tripura',
  'Uttar Pradesh',
  'Uttarakhand',
  'West Bengal',
  'Andaman and Nicobar Islands',
  'Chandigarh',
  'Dadra and Nagar Haveli and Daman and Diu',
  'Jammu and Kashmir',
  'Ladakh',
  'Lakshadweep',
  'Puducherry'
];
int noteWords(String input) =>
    RegExp(r'\S+', unicode: true).allMatches(input).length;

String opportunityDate(Object? value) {
  final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (date == null) return '';
  return DateFormat('d MMM y, HH:mm').format(date);
}

class NoteField extends StatelessWidget {
  const NoteField(
      {super.key,
      required this.controller,
      this.requiredNote = false,
      this.enabled = true});
  final TextEditingController controller;
  final bool requiredNote, enabled;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: controller,
        builder: (context, value, _) => TextFormField(
          controller: controller,
          enabled: enabled,
          minLines: 2,
          maxLines: 5,
          decoration: InputDecoration(
              constraints: const BoxConstraints(minHeight: 120),
              labelText: 'Note',
              counterText: '${noteWords(value.text)} / 400 words'),
          validator: (value) {
            final count = noteWords(value ?? '');
            if (count == 0 && requiredNote) return 'Enter a note';
            if (count > 400) return 'Use 400 words or fewer';
            return null;
          },
        ),
      );
}

class OpportunityImage extends StatefulWidget {
  const OpportunityImage(
      {super.key,
      required this.api,
      required this.id,
      required this.photoId,
      this.fit = BoxFit.contain});
  final Api api;
  final int id;
  final String photoId;
  final BoxFit fit;
  @override
  State<OpportunityImage> createState() => _OpportunityImageState();
}

class _OpportunityImageState extends State<OpportunityImage> {
  late final photo = widget.api.fetchOpportunityPhoto(
      '/api/opportunities/${widget.id}/photos/${widget.photoId}');
  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: photo,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return ErrorNotificationFailure(
                error: snapshot.error!,
                child: const Center(child: Icon(Icons.broken_image_outlined)));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return Image.memory(snapshot.data!, fit: widget.fit);
        },
      );
}
