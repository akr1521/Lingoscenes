import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { render, screen } from '@testing-library/react-native';
import { Card } from '@/components/Card';
import { colors } from '@/theme';

describe('Card', () => {
  it('renders its children', () => {
    render(
      <Card>
        <Text>Inside card</Text>
      </Card>,
    );

    expect(screen.getByText('Inside card')).toBeTruthy();
  });

  it('applies the default card styling', () => {
    const { UNSAFE_getByType } = render(
      <Card>
        <Text>Content</Text>
      </Card>,
    );

    const container = UNSAFE_getByType(View);
    const style = StyleSheet.flatten(container.props.style);
    expect(style.backgroundColor).toBe(colors.surface);
    expect(style.borderColor).toBe(colors.borderLight);
    expect(style.borderWidth).toBe(1);
  });

  it('merges a custom style over the default styling', () => {
    const { UNSAFE_getByType } = render(
      <Card style={{ padding: 40, backgroundColor: 'red' }}>
        <Text>Content</Text>
      </Card>,
    );

    const style = StyleSheet.flatten(UNSAFE_getByType(View).props.style);
    expect(style.padding).toBe(40);
    expect(style.backgroundColor).toBe('red');
    expect(style.borderColor).toBe(colors.borderLight);
  });

  it('renders multiple children in order', () => {
    render(
      <Card>
        <Text>First</Text>
        <Text>Second</Text>
      </Card>,
    );

    expect(screen.getByText('First')).toBeTruthy();
    expect(screen.getByText('Second')).toBeTruthy();
  });
});
