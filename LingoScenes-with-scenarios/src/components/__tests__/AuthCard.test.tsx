import React from 'react';
import { Platform, KeyboardAvoidingView, ScrollView, Text } from 'react-native';
import { render, screen } from '@testing-library/react-native';
import { AuthCard } from '../AuthCard';

describe('AuthCard', () => {
  const renderCard = (props: Partial<React.ComponentProps<typeof AuthCard>> = {}) =>
      render(
          <AuthCard title="Sign In to LingoScenes" greeting="Welcome back to LingoScenes!" {...props}>
            <Text>form-content</Text>
          </AuthCard>,
      );

  it('renders the title and greeting', () => {
    renderCard();
    expect(screen.getByText('Sign In to LingoScenes')).toBeTruthy();
    expect(screen.getByText('Welcome back to LingoScenes!')).toBeTruthy();
  });

  it('renders the avatar face', () => {
    renderCard();
    expect(screen.getByText('🙂')).toBeTruthy();
  });

  it('renders children inside the card', () => {
    renderCard();
    expect(screen.getByText('form-content')).toBeTruthy();
  });

  it('renders multiple children in order below the title', () => {
    render(
        <AuthCard title="Reset your password" greeting="We'll get you back in.">
          <Text>first</Text>
          <Text>second</Text>
        </AuthCard>,
    );
    const texts = screen.UNSAFE_root.findAll(
        (node: { type: unknown; props: Record<string, unknown> }) => node.type === Text && typeof node.props.children === 'string',
    );
    const labels: string[] = texts.map((n: { props: Record<string, unknown> }) => n.props.children as string);
    expect(labels.indexOf('Reset your password')).toBeLessThan(labels.indexOf('first'));
    expect(labels.indexOf('first')).toBeLessThan(labels.indexOf('second'));
  });

  it('updates when the title and greeting change', () => {
    const { rerender } = renderCard();
    rerender(
        <AuthCard title="Check your inbox" greeting="You're almost in!">
          <Text>form-content</Text>
        </AuthCard>,
    );
    expect(screen.getByText('Check your inbox')).toBeTruthy();
    expect(screen.getByText("You're almost in!")).toBeTruthy();
    expect(screen.queryByText('Sign In to LingoScenes')).toBeNull();
  });

  it('wraps content in a ScrollView that keeps taps on inputs', () => {
    renderCard();
    const scroll = screen.UNSAFE_getByType(ScrollView);
    expect(scroll.props.keyboardShouldPersistTaps).toBe('handled');
  });

  it('uses padding behavior for the keyboard on iOS', () => {
    const originalOS = Platform.OS;
    Object.defineProperty(Platform, 'OS', { value: 'ios', configurable: true });
    try {
      renderCard();
      expect(screen.UNSAFE_getByType(KeyboardAvoidingView).props.behavior).toBe('padding');
    } finally {
      Object.defineProperty(Platform, 'OS', { value: originalOS, configurable: true });
    }
  });

  it('leaves keyboard behavior undefined on Android', () => {
    const originalOS = Platform.OS;
    Object.defineProperty(Platform, 'OS', { value: 'android', configurable: true });
    try {
      renderCard();
      expect(screen.UNSAFE_getByType(KeyboardAvoidingView).props.behavior).toBeUndefined();
    } finally {
      Object.defineProperty(Platform, 'OS', { value: originalOS, configurable: true });
    }
  });
});
